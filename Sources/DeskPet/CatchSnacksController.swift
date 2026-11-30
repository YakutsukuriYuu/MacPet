import AppKit

/// Owns the two game panels; simulation and animation share PetBrain's existing tick.
final class CatchSnacksController {
    static let gameID = "catch-snacks"

    private weak var brain: PetBrain?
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
        mouseX: @escaping () -> CGFloat = { NSEvent.mouseLocation.x }
    ) {
        self.brain = brain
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
        let frame = context.screenFrame
        let canvas = CatchSnacksView(frame: NSRect(origin: .zero, size: frame.size))
        canvas.configure(snackURL: context.pack.catchSnacks.snackImageURL,
                         bonusURL: context.pack.catchSnacks.bonusImageURL)
        let fallingPanel = CatchSnacksPanel(frame: frame, levelOffset: 1, clickThrough: true)
        fallingPanel.contentView = canvas
        self.canvas = canvas
        self.fallingPanel = fallingPanel

        let hudSize = NSSize(width: min(440, max(260, frame.width - 24)), height: 104)
        let hudFrame = NSRect(x: frame.midX - hudSize.width / 2,
                              y: frame.maxY - hudSize.height - 12,
                              width: hudSize.width, height: hudSize.height)
        let hud = CatchSnacksHUDView(frame: NSRect(origin: .zero, size: hudSize))
        hud.onEnd = { [weak self] in self?.finish() }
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
        finish()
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
        let frame = context.screenFrame
        let requestedX = mouseX()
        let petFrame = brain.updateGameControl(
            centerX: requestedX.isFinite ? requestedX : context.petFrame.midX,
            dt: dt
        )
        guard active else { return }
        if model == nil {
            model = CatchSnacksGame(
                width: Double(frame.width),
                height: Double(max(1, frame.height - 120)),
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
        case .finished: finish()
        case .cancelled: cancel()
        case .countdown, .playing: break
        }
    }

    /// Both the time limit and “结束本局” settle the score exactly once.
    private func finish() {
        guard active, let context else { return }
        let score = model?.score ?? 0
        let bestCombo = model?.bestCombo ?? 0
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
        let isBest = Prefs.recordScore(score, for: Self.gameID, petID: context.pack.id)
        let best = Prefs.highScore(for: Self.gameID, petID: context.pack.id)
        hud?.showResult(score: score, best: best, bestCombo: bestCombo, isNewBest: isBest)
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
