import AppKit

/// Owns the two game panels; simulation and animation share PetBrain's existing tick.
final class CatchSnacksController {
    static let gameID = "catch-snacks"

    private weak var brain: PetBrain?
    private let economy: EconomyStore?
    private let duration: TimeInterval
    private let countdown: TimeInterval
    private let randomUnit: () -> Double
    private let mouseX: () -> CGFloat
    private var context: PetGameContext?
    private var model: CatchSnacksGame?
    private var canvas: CatchSnacksView?
    private var fallingPanel: CatchSnacksPanel?
    private var hud: CatchSnacksHUDView?
    private var hudPanel: CatchSnacksPanel?
    private var active = false
    private var session = UUID()
    private var closeResultTask: DispatchWorkItem?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init(
        brain: PetBrain,
        duration: TimeInterval = 40,
        countdown: TimeInterval = 3,
        randomUnit: @escaping () -> Double = { Double.random(in: 0..<1) },
        mouseX: @escaping () -> CGFloat = { NSEvent.mouseLocation.x },
        economy: EconomyStore? = nil
    ) {
        self.brain = brain
        self.economy = economy
        self.duration = duration.isFinite ? max(0, duration) : 40
        self.countdown = countdown.isFinite ? max(0, countdown) : 3
        self.randomUnit = randomUnit
        self.mouseX = mouseX
    }

    deinit {
        closeResultTask?.cancel()
        removeObservers()
        if active { brain?.endGameControl() }
        fallingPanel?.close()
        hudPanel?.close()
    }

    func start() {
        precondition(Thread.isMainThread)
        cancel()
        guard let brain else { return }
        let token = UUID()
        session = token
        guard let context = brain.beginGameControl(
            onTick: { [weak self] timestamp, dt in
                guard let self, self.session == token else { return }
                self.tick(at: timestamp, dt: dt)
            },
            onCancel: { [weak self] in
                guard let self, self.session == token else { return }
                self.cancel()
            }
        ) else { return }

        self.context = context
        active = true
        guard screenIsUnchanged(context) else {
            cancel()
            return
        }
        let frame = context.arenaFrame
        let hudFrame = resultHUDFrame(screen: context.screenFrame, arena: frame)
        guard dropHeight(in: frame, petFrame: context.petFrame, hudFrame: hudFrame) != nil else {
            rejectSmallArena()
            return
        }
        let canvas = CatchSnacksView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.configure(snackURL: context.pack.catchSnacks.snackImageURL,
                         bonusURL: context.pack.catchSnacks.bonusImageURL)
        let fallingPanel = CatchSnacksPanel(frame: frame, levelOffset: 1, clickThrough: true)
        fallingPanel.contentView = canvas
        self.canvas = canvas
        self.fallingPanel = fallingPanel

        let hud = CatchSnacksHUDView(frame: NSRect(origin: .zero, size: hudFrame.size))
        hud.onEnd = { [weak self] in self?.finish(completed: false) }
        hud.onReplay = { [weak self] in self?.start() }
        hud.onClose = { [weak self] in self?.cancel() }
        let hudPanel = CatchSnacksPanel(frame: hudFrame, levelOffset: 3, clickThrough: false)
        hudPanel.contentView = hud
        self.hud = hud
        self.hudPanel = hudPanel
        installObservers()
        // Establish the model on the first Brain tick, using exactly its clock origin.
        hud.showPlaying(score: 0, combo: 0, remaining: self.duration,
                        countdown: self.countdown > 0 ? Int(ceil(self.countdown)) : nil)
        fallingPanel.orderFrontRegardless()
        hudPanel.orderFrontRegardless()
    }

    func endRound() {
        finish(completed: false)
    }

    /// Cancellation discards the current score, including during countdown.
    func cancel() {
        precondition(Thread.isMainThread)
        session = UUID()
        closeResultTask?.cancel()
        closeResultTask = nil
        let ownedControl = active
        active = false
        model?.cancel()
        model = nil
        context = nil
        removeObservers()
        hud?.onEnd = nil
        hud?.onReplay = nil
        hud?.onClose = nil
        canvas?.clear()
        fallingPanel?.close()
        hudPanel?.close()
        fallingPanel = nil
        hudPanel = nil
        canvas = nil
        hud = nil
        // Clear our state before releasing control: Brain may synchronously cancel callbacks.
        if ownedControl { brain?.endGameControl() }
    }

    private func tick(at timestamp: TimeInterval, dt: TimeInterval) {
        guard active, let context, let brain else { return }
        guard screenIsUnchanged(context), brain.isGameControlled else {
            cancel()
            return
        }
        let frame = context.arenaFrame
        let requestedX = mouseX()
        let petFrame = brain.updateGameControl(
            centerX: requestedX.isFinite ? requestedX : context.petFrame.midX,
            dt: dt
        )
        guard active else { return }
        if model == nil {
            guard let hudPanel,
                  let height = dropHeight(in: frame, petFrame: petFrame, hudFrame: hudPanel.frame) else {
                rejectSmallArena()
                return
            }
            model = CatchSnacksGame(
                width: Double(frame.width),
                height: Double(height),
                catchY: Double(max(0, petFrame.minY - frame.minY + petFrame.height * 0.65)),
                catchHalfWidth: Double(max(18, petFrame.width * 0.3)),
                startedAt: timestamp,
                duration: duration,
                countdown: countdown,
                randomUnit: randomUnit
            )
        }
        guard var game = model else { return }
        let catches = game.update(at: timestamp, playerX: Double(petFrame.midX - frame.minX))
        model = game
        for caught in catches {
            let bonus = caught.item.kind == .bonus
            brain.gameCatch(animation: context.pack.catchSnacks.catchAnimation, bonus: bonus)
            canvas?.addFeedback(points: caught.points, combo: caught.combo, bonus: bonus,
                                at: CGPoint(x: CGFloat(caught.item.x), y: CGFloat(caught.item.y)),
                                timestamp: timestamp)
        }
        canvas?.show(items: game.items, at: timestamp)
        hud?.showPlaying(score: game.score, combo: game.combo,
                         remaining: game.remainingSeconds, countdown: game.countdownNumber)
        switch game.phase {
        case .finished: finish(completed: true)
        case .cancelled: cancel()
        case .countdown, .playing: break
        }
    }

    /// Record either ending once; only a naturally finished model can award coins.
    private func finish(completed: Bool) {
        precondition(Thread.isMainThread)
        guard active, let context else { return }
        // Capture the result before releasing state or invoking Brain callbacks.
        let result = (score: model?.score ?? 0, bestCombo: model?.bestCombo ?? 0,
                      natural: completed && model?.phase == .finished)
        let token = session
        active = false
        model = nil
        // endGameControl must discard callbacks without invoking onCancel for normal completion.
        brain?.endGameControl()
        guard session == token else { return }
        canvas?.clear()
        fallingPanel?.close()
        fallingPanel = nil
        canvas = nil
        let coins = result.natural
            ? (economy?.awardGameScore(result.score, sessionID: token, completed: true) ?? 0)
            : 0
        let isBest = Prefs.recordScore(result.score, for: Self.gameID, petID: context.pack.id)
        let best = Prefs.highScore(for: Self.gameID, petID: context.pack.id)
        hud?.showResult(score: result.score, best: best, bestCombo: result.bestCombo,
                        isNewBest: isBest, coins: coins, completed: result.natural)
        let lines = context.pack.catchSnacks.finishLines
        let line = lines.randomElement() ?? "和你一起玩真开心，下次再来吧！"
        brain?.showGameMessage(line)
        closeResultTask?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.session == token, !self.active else { return }
            self.cancel()
        }
        closeResultTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: task)
    }

    private func resultHUDFrame(screen: CGRect, arena: CGRect) -> CGRect {
        let size = CGSize(width: min(440, max(260, screen.width - 24)), height: 104)
        let preferred = CGRect(x: screen.midX - size.width / 2,
                               y: screen.maxY - size.height - 12,
                               width: size.width, height: size.height)
        let candidates = [
            preferred,
            CGRect(x: screen.minX + 12, y: preferred.minY, width: size.width, height: size.height),
            CGRect(x: screen.maxX - size.width - 12, y: preferred.minY,
                   width: size.width, height: size.height),
            CGRect(x: preferred.minX, y: arena.maxY + 8, width: size.width, height: size.height),
            CGRect(x: preferred.minX, y: arena.minY - size.height - 8,
                   width: size.width, height: size.height),
            CGRect(x: arena.minX - size.width - 8, y: arena.midY - size.height / 2,
                   width: size.width, height: size.height),
            CGRect(x: arena.maxX + 8, y: arena.midY - size.height / 2,
                   width: size.width, height: size.height),
        ]
        return candidates.first {
            screen.contains($0) && !$0.intersects(arena.insetBy(dx: -4, dy: -4))
        } ?? preferred
    }

    private func dropHeight(in arena: CGRect, petFrame: CGRect, hudFrame: CGRect) -> CGFloat? {
        guard [arena.minX, arena.minY, arena.width, arena.height,
               petFrame.minY, petFrame.width, petFrame.height].allSatisfy({ $0.isFinite }),
              petFrame.width > 0, petFrame.height > 0,
              arena.width >= max(40, petFrame.width), arena.height >= petFrame.height else {
            return nil
        }
        let catchY = petFrame.minY - arena.minY + petFrame.height * 0.65
        // The model spawns at height - 20. Keep its center strictly above the catch line.
        // On the default full screen, the HUD's 104pt height + 12pt top gap + 4pt
        // clearance preserves the original 120pt reservation without shrinking small arenas.
        let height = hudFrame.intersects(arena)
            ? min(arena.height, hudFrame.minY - arena.minY - 4)
            : arena.height
        guard catchY >= 0, height >= catchY + 24 else { return nil }
        return height
    }

    private func rejectSmallArena() {
        cancel()
        brain?.showGameMessage("活动区域太小，放大区域或调小宠物后再来接零食吧！")
    }

    private func screenIsUnchanged(_ context: PetGameContext) -> Bool {
        guard let screen = NSScreen.screens.first(where: {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                == context.screenNumber
        }) else { return false }
        return screen.visibleFrame == context.screenFrame
    }

    private func installObservers() {
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        observe(center, name: NSApplication.didChangeScreenParametersNotification)
        observe(workspace, name: NSWorkspace.willSleepNotification)
        observe(workspace, name: NSWorkspace.activeSpaceDidChangeNotification)
    }

    private func observe(_ center: NotificationCenter, name: Notification.Name) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            self?.cancel()
        }
        observers.append((center, token))
    }

    private func removeObservers() {
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
    }
}
