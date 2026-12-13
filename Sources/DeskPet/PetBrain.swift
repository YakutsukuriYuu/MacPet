import AppKit
import Combine

final class PetBrain: PetViewDelegate {
    enum Activity {
        case idle
        case walking
        case sleeping
        case dragging
        case falling
        case happy
    }

    let window: PetWindow
    private let view: PetView
    private var pack: PetPack
    private var assets: PetAssets
    private var animator: PetAnimator
    private var idleActions: [IdleAction]
    private var idleActionScheduler = IdleActionScheduler()
    private var behavior: ResolvedBehavior
    private var anchors: ResolvedAnchors
    private var speechConfig: ResolvedSpeech
    private(set) var overrides: PetOverrides
    private(set) var effectsStyle: ResolvedEffects
    private(set) var shadowStyle: ResolvedShadow
    private let speech = SpeechController()
    private let groundShadow = GroundShadow()
    private let effects: EffectsController

    @Published private(set) var scale: Int
    private(set) var activity: Activity = .idle
    private(set) var facing: Facing = .right
    private(set) var isHidden = false

    var contextMenuProvider: (() -> NSMenu?)?
    private(set) var isGameControlled = false
    private var gameTick: ((TimeInterval, TimeInterval) -> Void)?
    private var gameCancel: (() -> Void)?
    private var gamePlayback: IdleActionPlayback?

    private var timer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var now: TimeInterval = 0
    private var lastTick: TimeInterval = 0

    private var screen: NSScreen
    private var activityArea = Prefs.activityArea

    var activityBounds: CGRect {
        activityArea?.displayRect(
            in: screen.visibleFrame,
            minimumSize: CGSize(width: windowWidth, height: windowHeight)
        ) ?? screen.visibleFrame
    }
    private var origin: CGPoint
    private var floorY: CGFloat
    private var velocity = CGVector.zero

    private var nextIdleDecision: TimeInterval = 0
    private var walkUntil: TimeInterval = 0
    private var walkPixels: Double = 0
    private var walkDirection: CGFloat = 1
    private var blinkAt: TimeInterval = 0
    private var blinkUntil: TimeInterval = 0
    private var happyUntil: TimeInterval = 0
    private var lastInteraction: TimeInterval = 0

    private var pendingJumpAt: TimeInterval = 0
    private var stretchUntil: TimeInterval = 0
    private var currentSquash: CGFloat = 1
    private var squashTarget: CGFloat = 1
    private var squashVelocity: CGFloat = 0

    private var nextZzzAt: TimeInterval = 0
    private var nextSweatAt: TimeInterval = 0
    private var lastDustAt: TimeInterval = 0
    private var nextSpeechAt: TimeInterval = 0
    private var lastSpeechLine: String?

    private var currentFramePath = ""
    private var currentFacing: Facing = .right
    private var currentPixelScale = 0
    private var currentSquashPercent = 0

    private var pressPoint: CGPoint = .zero
    private var grabOffset: CGPoint = .zero
    private var pressActivity: Activity = .idle
    private var draggingStarted = false
    private var isMousePressed = false
    private var dragSamples: [(time: TimeInterval, point: CGPoint)] = []

    var isSleeping: Bool { activity == .sleeping }
    var scalePresets: [Int] { pack.scalePresets }
    var petID: String { pack.id }
    var petName: String { pack.displayName }

    private var windowWidth: CGFloat { CGFloat(pack.canvasWidth * scale) }
    private var windowHeight: CGFloat { CGFloat(pack.canvasHeight * scale) }
    private var contentHeight: CGFloat { CGFloat(pack.canvasHeight * scale) }

    private var feetPoint: CGPoint {
        CGPoint(x: origin.x + windowWidth / 2, y: origin.y + 1)
    }

    private var headPoint: CGPoint {
        CGPoint(
            x: origin.x + windowWidth * anchors.head.x,
            y: origin.y + contentHeight * anchors.head.y
        )
    }

    private var zzzPoint: CGPoint {
        CGPoint(
            x: origin.x + windowWidth * anchors.zzz.x,
            y: origin.y + contentHeight * anchors.zzz.y
        )
    }

    private var sweatPoint: CGPoint {
        CGPoint(
            x: origin.x + windowWidth * anchors.sweat.x,
            y: origin.y + contentHeight * anchors.sweat.y
        )
    }

    private var speechAnchor: CGPoint {
        CGPoint(
            x: window.frame.minX + window.frame.width * anchors.speech.x,
            y: window.frame.minY + window.frame.height * anchors.speech.y
        )
    }

    // MARK: - Lifecycle

    init(pack: PetPack) {
        let startScale = Self.resolveScale(
            Prefs.scale(for: pack.id, fallback: pack.defaultScale),
            pack: pack
        )
        let mouse = NSEvent.mouseLocation
        let petSize = NSSize(
            width: CGFloat(pack.canvasWidth * startScale),
            height: CGFloat(pack.canvasHeight * startScale)
        )
        let savedX = Prefs.savedX
        let savedScreen = savedX.flatMap { x in
            NSScreen.screens.first { $0.frame.minX <= x && x <= $0.frame.maxX }
        }
        let startScreen = savedScreen
            ?? NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens[0]

        let visible = startScreen.visibleFrame
        let startX = savedX ?? (visible.midX - petSize.width / 2)

        self.pack = pack
        self.assets = PetAssets(pack: pack)
        self.animator = PetAnimator(pack: pack)
        self.idleActions = pack.idleActions
        let overrides = Prefs.overrides(for: pack.id)
        self.overrides = overrides
        self.behavior = pack.behavior.applying(overrides.behavior)
        self.anchors = pack.anchors
        self.speechConfig = pack.speech.applying(overrides.speech)
        self.effectsStyle = pack.effects.applying(overrides.effects)
        self.shadowStyle = pack.shadow.applying(overrides.shadow)
        self.scale = startScale
        self.screen = startScreen
        self.window = PetWindow(size: petSize)
        self.view = PetView(frame: NSRect(origin: .zero, size: petSize))
        self.origin = CGPoint(x: startX, y: visible.minY)
        self.floorY = visible.minY
        self.effects = EffectsController(scale: startScale)

        window.contentView = view
        view.autoresizingMask = [.width, .height]
        view.delegate = self

        effects.configure(style: effectsStyle)
        groundShadow.configure(style: shadowStyle)
        speech.configure(speechConfig)

        let timestamp = ProcessInfo.processInfo.systemUptime
        now = timestamp
        lastTick = timestamp
        lastInteraction = timestamp
        nextIdleDecision = timestamp + random(in: behavior.idleDelay)
        blinkAt = timestamp + random(in: behavior.blinkEvery)
        nextZzzAt = timestamp
        nextSpeechAt = timestamp + Self.firstSpeechDelay(speechConfig)
        idleActionScheduler.reset(at: timestamp, interval: behavior.idleActionEvery)

        clampToScreen()
        window.setFrame(
            NSRect(x: origin.x, y: origin.y, width: petSize.width, height: petSize.height),
            display: false
        )
        renderFrame(force: true)

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification,
                     NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.didWakeNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.restorePresentation()
            })
        }
    }

    deinit {
        timer?.invalidate()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    func start() {
        isHidden = !Prefs.visible
        if isHidden {
            window.orderOut(nil)
            effects.setVisible(false)
            groundShadow.hide()
        } else {
            window.present()
            effects.setVisible(true)
        }

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func saveState() {
        Prefs.savedX = origin.x
        Prefs.setScale(scale, for: pack.id)
    }

    // MARK: - Frame loop

    private func tick() {
        let timestamp = ProcessInfo.processInfo.systemUptime
        let dt = min(max(timestamp - lastTick, 0), 0.05)
        lastTick = timestamp
        now = timestamp

        refreshScreen()
        if stretchUntil > 0, now >= stretchUntil {
            stretchUntil = 0
            squashTarget = 1
        }
        updateSquash(dt: dt)
        if let gameTick {
            gameTick(now, dt)
        } else {
            step(dt: dt)
        }
        applyWindowPosition()
        updateSpeech()
        groundShadow.update(
            petOrigin: origin,
            petWidth: windowWidth,
            floorY: floorY,
            scale: scale,
            petVisible: !isHidden
        )
        updateEffects()
        renderFrame()
        if !window.isVisible {
            restorePresentation()
        }
    }

    private func restorePresentation() {
        guard !isHidden, !NSApp.isHidden else { return }
        renderFrame(force: true)
        window.present()
    }

    private func updateSquash(dt: TimeInterval) {
        let stiffness: CGFloat = 300
        let damping: CGFloat = 15
        squashVelocity += (squashTarget - currentSquash) * stiffness * CGFloat(dt)
        squashVelocity *= exp(-damping * CGFloat(dt))
        currentSquash += squashVelocity * CGFloat(dt)
        currentSquash = min(max(currentSquash, 0.70), 1.18)
    }

    private func step(dt: TimeInterval) {
        if pendingJumpAt > 0 {
            if now >= pendingJumpAt {
                launchJump()
            } else {
                return
            }
        }

        if isMousePressed, activity != .dragging { return }

        switch activity {
        case .idle:
            let sleepAt = behavior.sleepAfter.map { lastInteraction + $0 }
            if let sleepAt, now >= sleepAt,
               (idleActionScheduler.playback?.endsAt ?? now) <= now {
                sleep()
                break
            }
            let wasPerformingAction = idleActionScheduler.playback != nil
            let canStart = behavior.idleActionsEnabled && !isHidden
                && !idleActions.isEmpty && origin.y <= floorY + 1
                && now - lastInteraction >= 2 && now >= blinkUntil
            if idleActionScheduler.update(
                at: now,
                actions: idleActions,
                interval: behavior.idleActionEvery,
                canStart: canStart,
                sleepAt: sleepAt
            ) != nil {
                break
            }
            if wasPerformingAction {
                nextIdleDecision = now + random(in: behavior.idleDelay)
                blinkAt = now + random(in: behavior.blinkEvery)
            }
            if now >= nextIdleDecision, now >= blinkUntil {
                decideNextActivity()
                break
            }
            maybeBlink()
        case .walking:
            walk(dt: dt)
        case .sleeping:
            break
        case .happy:
            if now >= happyUntil { beginIdle(extraDelay: 0.6) }
        case .dragging:
            if now >= nextSweatAt {
                effects.spawnSweat(at: sweatPoint)
                nextSweatAt = now + 0.65
            }
        case .falling:
            fall(dt: dt)
        }
    }

    private func updateSpeech() {
        guard speechConfig.enabled, !isHidden, !isGameControlled else {
            speech.hide()
            return
        }

        if speech.isVisible {
            speech.updatePosition(anchor: speechAnchor, screenFrame: screen.visibleFrame)
        }

        if activity == .sleeping || activity == .falling {
            speech.hide()
            return
        }

        guard activity == .idle || activity == .walking else { return }
        guard now >= nextSpeechAt, !speech.isVisible else { return }
        speak(category: activity == .walking ? "walk" : "idle", fallbackToIdle: true)
    }

    private func speak(category: String, fallbackToIdle: Bool) {
        var lines = speechConfig.categoryLines(category)
        if lines.isEmpty, fallbackToIdle {
            lines = speechConfig.categoryLines("idle")
        }
        guard !lines.isEmpty else { return }

        var candidates = lines
        if let last = lastSpeechLine, candidates.count > 1 {
            candidates.removeAll { $0 == last }
        }
        guard let line = candidates.randomElement() else { return }

        lastSpeechLine = line
        speech.show(line: line, anchor: speechAnchor, screenFrame: screen.visibleFrame)
        nextSpeechAt = now + random(in: speechConfig.every)
    }

    private func updateEffects() {
        guard !isHidden else { return }
        if activity == .sleeping {
            if now >= nextZzzAt {
                effects.spawnZzz(at: zzzPoint)
                nextZzzAt = now + 1.3
            }
        }
    }

    private func maybeBlink() {
        if now >= blinkAt {
            blinkUntil = now + behavior.blinkDuration
            blinkAt = now + random(in: behavior.blinkEvery)
        }
    }

    private func cancelIdleAction() {
        idleActionScheduler.cancel(at: now, interval: behavior.idleActionEvery)
    }

    private func decideNextActivity() {
        let duration = random(in: behavior.walkDuration)
        let bounds = activityBounds
        let reserve = behavior.idleActionsEnabled ? idleActions.first(where: \.beforeSleep)?.duration ?? 0 : 0
        guard Double.random(in: 0..<1) < 0.55,
              now + duration + reserve < lastInteraction + (behavior.sleepAfter ?? .infinity),
              let direction = Self.walkHeading(
                left: origin.x - bounds.minX, right: bounds.maxX - windowWidth - origin.x,
                distance: behavior.walkSpeed * CGFloat(duration), preferRight: Bool.random()
              ) else {
            nextIdleDecision = now + random(in: behavior.idleDelay)
            return
        }
        activity = .walking
        facing = direction
        walkDirection = facing == .right ? 1 : -1
        walkPixels = 0
        walkUntil = now + duration
    }

    static func walkHeading(left: CGFloat, right: CGFloat, distance: CGFloat, preferRight: Bool) -> Facing? {
        // Avoid flickering between headings when there is barely room for a step.
        guard max(left, right) >= min(distance, 12) else { return nil }
        if min(left, right) >= distance { return preferRight ? .right : .left }
        return right > left ? .right : .left
    }

    private func walk(dt: TimeInterval) {
        let bounds = activityBounds
        let limit = max(bounds.minX, bounds.maxX - windowWidth)
        let x = origin.x + walkDirection * behavior.walkSpeed * CGFloat(dt)
        let nextX = min(max(x, bounds.minX), limit)
        walkPixels += Double(abs(nextX - origin.x)) / Double(scale)
        origin.x = nextX
        if now >= walkUntil || x <= bounds.minX || x >= limit {
            beginIdle(extraDelay: 0.5)
        }
    }

    private func fall(dt: TimeInterval) {
        velocity.dy -= behavior.gravity * CGFloat(dt)
        origin.x += velocity.dx * CGFloat(dt)
        origin.y += velocity.dy * CGFloat(dt)

        let bounds = activityBounds
        if origin.x < bounds.minX {
            origin.x = bounds.minX
            velocity.dx = -velocity.dx * 0.4
        } else if origin.x > max(bounds.minX, bounds.maxX - windowWidth) {
            origin.x = max(bounds.minX, bounds.maxX - windowWidth)
            velocity.dx = -velocity.dx * 0.4
        }

        if origin.y > max(floorY, bounds.maxY - windowHeight) {
            origin.y = max(floorY, bounds.maxY - windowHeight)
            velocity.dy = -abs(velocity.dy) * 0.25
        }

        if origin.y <= floorY {
            origin.y = floorY
            if abs(velocity.dy) > 260 {
                velocity.dy = -velocity.dy * 0.32
                velocity.dx *= 0.7
                if now - lastDustAt > 0.18 {
                    effects.spawnDust(at: feetPoint)
                    lastDustAt = now
                }
            } else {
                velocity = .zero
                currentSquash = 0.80
                squashVelocity = 0
                squashTarget = 1
                effects.spawnDust(at: feetPoint)
                beginIdle(extraDelay: 0.3)
            }
        }
    }

    private func beginIdle(extraDelay: TimeInterval) {
        activity = .idle
        velocity = .zero
        squashTarget = 1
        nextIdleDecision = now + random(in: behavior.idleDelay) + extraDelay
        blinkAt = min(blinkAt, now + Double.random(in: 1.5...4.0))
    }

    private func sleep() {
        guard activity != .sleeping else { return }
        cancelIdleAction()
        pendingJumpAt = 0
        activity = .sleeping
        velocity = .zero
        squashTarget = 1
        nextZzzAt = now + 0.35
        speech.hide()
    }

    private func wake() {
        guard activity == .sleeping else { return }
        activity = .idle
        lastInteraction = now
        cancelIdleAction()
        nextIdleDecision = now + 1.5
        blinkAt = now + 2.0
        effects.clear()
        nextSpeechAt = max(nextSpeechAt, now + 4)
    }

    private func react(clickCount: Int) {
        lastInteraction = now
        cancelIdleAction()

        if clickCount >= 2 {
            startJumpPreparation()
            return
        }

        guard activity != .falling, activity != .dragging else { return }
        if activity == .sleeping { wake() }
        activity = .happy
        happyUntil = now + behavior.happyDuration
        currentSquash = 0.94
        squashVelocity = 0
        squashTarget = 1
        effects.spawnHearts(at: headPoint)
        speak(category: "click", fallbackToIdle: false)
    }

    private func startJumpPreparation() {
        guard activity != .falling, activity != .dragging, pendingJumpAt == 0 else { return }
        cancelIdleAction()
        if activity == .sleeping { wake() }
        if activity == .walking { beginIdle(extraDelay: 0.2) }
        activity = .idle
        pendingJumpAt = now + 0.10
        squashTarget = 0.84
        nextIdleDecision = max(nextIdleDecision, now + 0.6)
        speech.hide()
    }

    private func launchJump() {
        pendingJumpAt = 0
        activity = .falling
        speech.hide()
        velocity = CGVector(dx: 0, dy: behavior.jumpVelocity)
        squashTarget = 1.14
        stretchUntil = now + 0.12
        effects.spawnDust(at: feetPoint)
        effects.spawnSparkles(at: feetPoint)
        lastDustAt = now
    }

    // MARK: - Geometry

    private static func screenNumber(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private func refreshScreen() {
        let screens = NSScreen.screens
        let center = CGPoint(x: origin.x + windowWidth / 2, y: origin.y + windowHeight / 2)
        if let area = activityArea,
           let selected = screens.first(where: { Self.screenNumber($0) == area.screenNumber }) {
            screen = selected
        } else if activityArea == nil, activity != .dragging,
                  let candidate = screens.first(where: { $0.frame.contains(center) }) {
            screen = candidate
        } else {
            // Preserve the requested display ID, so reconnecting it restores the area there.
            screen = screens.first(where: { Self.screenNumber($0) == Self.screenNumber(screen) })
                ?? NSScreen.main ?? screens.first ?? screen
        }
        let bounds = activityBounds
        floorY = bounds.minY
        origin.x = min(max(origin.x, bounds.minX), max(bounds.minX, bounds.maxX - windowWidth))
        if activity == .falling || activity == .dragging {
            origin.y = min(max(origin.y, floorY), max(floorY, bounds.maxY - windowHeight))
        } else {
            origin.y = floorY
        }
    }

    func setActivityArea(_ area: ActivityArea?) {
        interruptGameControl()
        now = max(now, ProcessInfo.processInfo.systemUptime)
        activityArea = area.flatMap { $0.isValid ? $0 : nil }
        Prefs.activityArea = activityArea
        cancelIdleAction()
        isMousePressed = false
        draggingStarted = false
        dragSamples.removeAll()
        pendingJumpAt = 0
        stretchUntil = 0
        currentSquash = 1
        squashTarget = 1
        squashVelocity = 0
        blinkUntil = 0
        happyUntil = 0
        lastInteraction = now
        speech.hide()
        effects.clear()
        beginIdle(extraDelay: 0.8)
        clampToScreen()
        applyWindowPosition()
        renderFrame(force: true)
        saveState()
    }

    private func applyWindowPosition() {
        let bounds = activityBounds
        let maxX = max(bounds.minX, bounds.maxX - windowWidth)
        let maxY = max(bounds.minY, bounds.maxY - windowHeight)
        // Clamp after rounding as fractional area edges need not lie on whole points.
        let grounded = activity != .falling && activity != .dragging
        let target = CGPoint(
            x: min(max((origin.x + horizontalBob()).rounded(), bounds.minX), maxX),
            y: grounded ? bounds.minY : min(max(origin.y.rounded(), bounds.minY), maxY)
        )
        if window.frame.origin != target {
            window.setFrameOrigin(target)
        }
    }

    private func horizontalBob() -> CGFloat {
        guard !isGameControlled, pack.proceduralMotion, activity == .walking else { return 0 }
        return CGFloat(sin(now * 12.0)) * 1.5
    }

    private func clampToScreen() {
        refreshScreen()
    }

    // MARK: - Rendering

    private func desiredSemantic() -> PetAnimator.Semantic {
        if !isGameControlled, now < blinkUntil,
           activity == .idle, idleActionScheduler.playback == nil,
           pack.animation("blink") != nil {
            return .blink
        }
        switch activity {
        case .idle: return .idle
        case .walking: return .walk
        case .sleeping: return .sleep
        case .dragging: return .drag
        case .falling: return .fall
        case .happy: return .happy
        }
    }

    private func renderFrame(force: Bool = false) {
        let path: String?
        if isGameControlled, let playback = gamePlayback, now < playback.endsAt {
            path = animator.framePath(at: now, playback: playback)
        } else if activity == .idle, let playback = idleActionScheduler.playback {
            path = animator.framePath(at: now, playback: playback)
        } else {
            path = animator.framePath(at: now, semantic: desiredSemantic(), walkPixels: isGameControlled ? nil : walkPixels)
        }
        guard let path else { return }

        let backing = max(1, Int(window.backingScaleFactor.rounded()))
        // When a custom pack is too large for a Retina raster, let the view
        // enlarge a smaller nearest-neighbour image instead of disappearing.
        var pixelScale = scale * backing
        while pixelScale > 1, !PetAssets.canRender(width: pack.canvasWidth, height: pack.canvasHeight, scale: pixelScale) {
            pixelScale /= 2
        }
        let squashPercent = max(60, min(120, Int((currentSquash * 100).rounded())))

        if !force,
           path == currentFramePath,
           facing == currentFacing,
           pixelScale == currentPixelScale,
           squashPercent == currentSquashPercent {
            return
        }

        guard let image = assets.image(
            path: path,
            scale: pixelScale,
            facing: facing,
            verticalScale: CGFloat(squashPercent) / 100
        ) else {
            return
        }

        currentFramePath = path
        currentFacing = facing
        currentPixelScale = pixelScale
        currentSquashPercent = squashPercent
        view.cgImage = image
    }

    // MARK: - Pack switching

    func switchPack(to newPack: PetPack) {
        interruptGameControl()
        let centerX = origin.x + windowWidth / 2
        let bottomY = origin.y

        pack = newPack
        assets = PetAssets(pack: newPack)
        animator = PetAnimator(pack: newPack)
        idleActions = newPack.idleActions
        let newOverrides = Prefs.overrides(for: newPack.id)
        overrides = newOverrides
        behavior = newPack.behavior.applying(newOverrides.behavior)
        anchors = newPack.anchors
        speechConfig = newPack.speech.applying(newOverrides.speech)
        effectsStyle = newPack.effects.applying(newOverrides.effects)
        shadowStyle = newPack.shadow.applying(newOverrides.shadow)
        scale = Self.resolveScale(
            Prefs.scale(for: newPack.id, fallback: newPack.defaultScale),
            pack: newPack
        )

        effects.setScale(scale)
        effects.configure(style: effectsStyle)
        effects.clear()
        groundShadow.configure(style: shadowStyle)

        let size = NSSize(width: windowWidth, height: windowHeight)
        window.setFrame(
            NSRect(x: origin.x, y: origin.y, width: size.width, height: size.height),
            display: false
        )
        view.frame = NSRect(origin: .zero, size: size)
        origin = CGPoint(x: centerX - size.width / 2, y: bottomY)

        speech.configure(speechConfig)
        lastSpeechLine = nil
        nextSpeechAt = now + Self.firstSpeechDelay(speechConfig)

        activity = .idle
        velocity = .zero
        pendingJumpAt = 0
        stretchUntil = 0
        currentSquash = 1
        squashVelocity = 0
        squashTarget = 1
        blinkUntil = 0
        blinkAt = now + random(in: behavior.blinkEvery)
        nextIdleDecision = now + random(in: behavior.idleDelay)
        idleActionScheduler.reset(at: now, interval: behavior.idleActionEvery)
        lastInteraction = now
        isMousePressed = false
        draggingStarted = false
        currentFramePath = ""
        currentSquashPercent = 0

        clampToScreen()
        applyWindowPosition()
        renderFrame(force: true)
    }

    // MARK: - Game control

    func beginGameControl(
        onTick: @escaping (TimeInterval, TimeInterval) -> Void,
        onCancel: @escaping () -> Void
    ) -> PetGameContext? {
        guard !isGameControlled, activity != .dragging else { return nil }
        now = max(now, ProcessInfo.processInfo.systemUptime)
        showPet()
        if activity == .sleeping { wake() }
        refreshScreen()
        cancelIdleAction()
        velocity = .zero
        pendingJumpAt = 0
        stretchUntil = 0
        currentSquash = 1
        squashVelocity = 0
        squashTarget = 1
        blinkUntil = 0
        draggingStarted = false
        dragSamples.removeAll()
        gamePlayback = nil
        happyUntil = 0
        isMousePressed = false
        origin.y = floorY
        activity = .idle
        speech.hide()
        effects.clear()
        clampToScreen()
        animator.reset()
        isGameControlled = true
        gameTick = onTick
        gameCancel = onCancel
        applyWindowPosition()
        renderFrame(force: true)
        let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        return PetGameContext(
            pack: pack,
            screenNumber: number,
            screenFrame: screen.visibleFrame,
            arenaFrame: activityBounds,
            petFrame: CGRect(x: origin.x, y: floorY, width: windowWidth, height: windowHeight),
            scale: scale
        )
    }

    @discardableResult
    func updateGameControl(centerX: CGFloat, dt: TimeInterval) -> CGRect {
        guard isGameControlled else { return window.frame }
        let bounds = activityBounds
        let target = min(max(centerX - windowWidth / 2, bounds.minX), max(bounds.minX, bounds.maxX - windowWidth))
        let previousX = origin.x
        origin.x += (target - origin.x) * min(1, max(0, CGFloat(dt)) * 18)
        origin.y = floorY
        let movement = origin.x - previousX
        if abs(movement) > 0.25 { facing = movement < 0 ? .left : .right }
        if now >= happyUntil {
            gamePlayback = nil
            activity = abs(movement) > 0.25 ? .walking : .idle
        }
        return CGRect(x: origin.x, y: origin.y, width: windowWidth, height: windowHeight)
    }

    func gameCatch(animation: String?, bonus: Bool) {
        guard isGameControlled else { return }
        let name = animation ?? "happy"
        var duration = behavior.happyDuration
        if let clip = pack.animation(name), !clip.frames.isEmpty, clip.fps > 0 {
            duration = Double(clip.frames.count) / clip.fps
            gamePlayback = IdleActionPlayback(animation: name, startedAt: now, duration: duration)
        }
        activity = .happy
        happyUntil = now + duration
        currentSquash = 0.94
        squashVelocity = 0
        squashTarget = 1
        animator.reset()
        if bonus { effects.spawnSparkles(at: headPoint) }
        else { effects.spawnHearts(at: headPoint) }
    }

    func endGameControl() {
        guard isGameControlled else { return }
        isGameControlled = false
        gameTick = nil
        gameCancel = nil
        gamePlayback = nil
        now = max(now, ProcessInfo.processInfo.systemUptime)
        refreshScreen()
        origin.y = floorY
        pendingJumpAt = 0
        stretchUntil = 0
        currentSquash = 1
        squashVelocity = 0
        squashTarget = 1
        isMousePressed = false
        draggingStarted = false
        dragSamples.removeAll()
        blinkUntil = 0
        happyUntil = 0
        lastInteraction = now
        idleActionScheduler.reset(at: now, interval: behavior.idleActionEvery)
        blinkAt = now + random(in: behavior.blinkEvery)
        nextSpeechAt = now + Self.firstSpeechDelay(speechConfig)
        speech.hide()
        effects.clear()
        beginIdle(extraDelay: 0.8)
        clampToScreen()
        animator.reset()
        applyWindowPosition()
        renderFrame(force: true)
    }

    private func interruptGameControl() {
        guard isGameControlled else { return }
        let cancel = gameCancel
        endGameControl()
        cancel?()
    }

    func showGameMessage(_ line: String) {
        guard !isGameControlled, !isHidden, speechConfig.enabled else { return }
        speech.show(line: line, anchor: speechAnchor, screenFrame: screen.visibleFrame)
    }

    // MARK: - Settings

    var settingsSnapshot: PetSettingsSnapshot {
        PetSettingsSnapshot(
            petID: pack.id,
            petName: pack.displayName,
            scale: scale,
            scalePresets: pack.scalePresets,
            behavior: behavior,
            effects: effectsStyle,
            speech: speechConfig,
            shadow: shadowStyle,
            idleActionCount: idleActions.count,
            isHidden: isHidden
        )
    }

    func setOverrides(_ newValue: PetOverrides) {
        overrides = newValue
        Prefs.setOverrides(newValue, for: pack.id)

        behavior = pack.behavior.applying(newValue.behavior)
        speechConfig = pack.speech.applying(newValue.speech)
        effectsStyle = pack.effects.applying(newValue.effects)
        shadowStyle = pack.shadow.applying(newValue.shadow)
        if !behavior.idleActionsEnabled { cancelIdleAction() }

        effects.configure(style: effectsStyle)
        groundShadow.configure(style: shadowStyle)
        speech.configure(speechConfig)
        if !speechConfig.enabled {
            speech.hide()
        }
    }

    func resetCustomization() {
        Prefs.clearOverrides(for: pack.id)
        overrides = PetOverrides()
        behavior = pack.behavior
        speechConfig = pack.speech
        effectsStyle = pack.effects
        shadowStyle = pack.shadow
        cancelIdleAction()

        effects.configure(style: effectsStyle)
        groundShadow.configure(style: shadowStyle)
        speech.configure(speechConfig)
        speech.hide()

        if scale != pack.defaultScale, pack.scalePresets.contains(pack.defaultScale) {
            changeScale(pack.defaultScale)
        }
    }

    // MARK: - Public commands

    func toggleVisibility() {
        isHidden ? showPet() : hidePet()
    }

    func showPet() {
        if isHidden {
            isHidden = false
            lastInteraction = now
            cancelIdleAction()
            nextIdleDecision = now + 2.0
        }
        clampToScreen()
        applyWindowPosition()
        restorePresentation()
        effects.setVisible(true)
        Prefs.visible = true
    }

    func hidePet() {
        guard !isHidden else { return }
        interruptGameControl()
        isHidden = true
        cancelIdleAction()
        isMousePressed = false
        window.orderOut(nil)
        effects.setVisible(false)
        groundShadow.hide()
        speech.hide()
        Prefs.visible = false
    }

    func toggleSleep() {
        interruptGameControl()
        lastInteraction = now
        cancelIdleAction()
        if activity == .sleeping {
            wake()
        } else {
            sleep()
        }
    }

    func playWithPet() {
        interruptGameControl()
        lastInteraction = now
        cancelIdleAction()
        guard activity != .falling, activity != .dragging else { return }
        if activity == .sleeping { wake() }
        if activity == .walking { beginIdle(extraDelay: 0.2) }
        activity = .happy
        happyUntil = now + behavior.happyDuration
        currentSquash = 0.94
        squashVelocity = 0
        squashTarget = 1
        effects.spawnHearts(at: headPoint)
        speak(category: "click", fallbackToIdle: false)
    }

    /// Returns acceptance only; inventory and currency remain the shop's responsibility.
    @discardableResult
    func feedFood(_ product: FoodProduct) -> Bool {
        guard !isGameControlled, !isMousePressed, activity != .dragging,
              activity != .falling, pendingJumpAt == 0 else { return false }
        now = max(now, ProcessInfo.processInfo.systemUptime)
        showPet()
        if activity == .sleeping { wake() }
        cancelIdleAction()
        lastInteraction = now
        velocity = .zero
        stretchUntil = 0
        blinkUntil = 0
        activity = .happy
        happyUntil = now + (product == .meal ? 2.4 : 1.2)
        currentSquash = 0.94
        squashVelocity = 0
        squashTarget = 1
        clampToScreen()
        applyWindowPosition()
        effects.spawnHearts(at: headPoint)
        if product == .meal { effects.spawnSparkles(at: headPoint) }
        if speechConfig.enabled {
            let line = product == .meal ? "吃饱啦，谢谢你！" : "好好吃，谢谢你！"
            lastSpeechLine = line
            speech.show(line: line, anchor: speechAnchor, screenFrame: screen.visibleFrame)
        }
        nextSpeechAt = max(happyUntil, now + random(in: speechConfig.every))
        animator.reset()
        renderFrame(force: true)
        return true
    }

    func demoJump() {
        interruptGameControl()
        startJumpPreparation()
    }

    /// Development aid: play a declared action without waiting for the random timer.
    @discardableResult
    func previewIdleAction(named name: String) -> Bool {
        guard !isGameControlled, !isHidden, !isMousePressed, activity != .dragging, activity != .falling,
              pendingJumpAt == 0, let action = idleActions.first(where: { $0.animation == name }) else {
            return false
        }
        now = max(now, ProcessInfo.processInfo.systemUptime)
        if activity == .sleeping { wake() }
        beginIdle(extraDelay: action.duration)
        lastInteraction = now
        blinkUntil = 0
        idleActionScheduler.start(action, at: now)
        renderFrame(force: true)
        return true
    }

    func changeScale(_ newScale: Int) {
        guard pack.scalePresets.contains(newScale), newScale != scale else { return }
        interruptGameControl()
        let centerX = origin.x + windowWidth / 2
        let bottomY = origin.y
        scale = newScale
        Prefs.setScale(newScale, for: pack.id)
        effects.setScale(scale)

        let size = NSSize(width: windowWidth, height: windowHeight)
        window.setFrame(
            NSRect(x: origin.x, y: origin.y, width: size.width, height: size.height),
            display: false
        )
        view.frame = NSRect(origin: .zero, size: size)
        origin = CGPoint(x: centerX - windowWidth / 2, y: bottomY)

        clampToScreen()
        currentFramePath = ""
        currentSquashPercent = 0
        applyWindowPosition()
        renderFrame(force: true)
    }

    func recenter(at mouse: CGPoint = NSEvent.mouseLocation) {
        interruptGameControl()
        lastInteraction = now
        cancelIdleAction()
        if activityArea != nil {
            refreshScreen()
        } else {
            // Move the origin before refreshScreen can select the old display by its center.
            screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
                ?? NSScreen.main ?? screen
        }
        let bounds = activityBounds
        origin = CGPoint(x: bounds.midX - windowWidth / 2, y: bounds.minY)
        clampToScreen()
        applyWindowPosition()
    }

    /// Development aid: rasterise the pet view itself (used by `--snapshot-window`).
    func snapshot(to path: String) {
        view.layoutSubtreeIfNeeded()
        guard let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: representation)
        guard let data = representation.representation(using: .png, properties: [:]) else { return }
        do {
            try data.write(to: URL(fileURLWithPath: path))
            print("wrote \(path)")
        } catch {
            FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
        }
    }

    // MARK: - PetViewDelegate

    func petView(_ view: PetView, mouseDown event: NSEvent) {
        guard !isGameControlled else { return }
        let timestamp = ProcessInfo.processInfo.systemUptime
        now = max(now, timestamp)
        lastInteraction = timestamp
        isMousePressed = true
        cancelIdleAction()

        // A new press takes ownership before the next tick can launch a queued jump.
        if pendingJumpAt > 0 {
            pendingJumpAt = 0
            currentSquash = 1
            squashTarget = 1
            squashVelocity = 0
        }
        pressActivity = activity
        if activity == .sleeping {
            wake()
        }
        if activity == .walking {
            beginIdle(extraDelay: 0.2)
        }

        pressPoint = NSEvent.mouseLocation
        grabOffset = CGPoint(x: pressPoint.x - origin.x, y: pressPoint.y - origin.y)
        draggingStarted = false
        dragSamples = [(timestamp, pressPoint)]
    }

    func petView(_ view: PetView, mouseDragged event: NSEvent) {
        drag(to: NSEvent.mouseLocation)
    }

    func drag(to point: CGPoint) {
        guard !isGameControlled, isMousePressed else { return }
        let timestamp = ProcessInfo.processInfo.systemUptime

        if !draggingStarted {
            let dx = point.x - pressPoint.x
            let dy = point.y - pressPoint.y
            guard hypot(dx, dy) >= 3 else { return }
            draggingStarted = true
            activity = .dragging
            velocity = .zero
            nextSweatAt = timestamp + 0.35
            speak(category: "drag", fallbackToIdle: false)
        }

        lastInteraction = timestamp
        dragSamples.append((timestamp, point))
        if dragSamples.count > 16 {
            dragSamples.removeFirst(dragSamples.count - 16)
        }

        if activityArea == nil,
           let candidate = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            screen = candidate
            // Move the candidate origin too, so refresh does not reselect the old display.
            origin = CGPoint(x: point.x - grabOffset.x, y: point.y - grabOffset.y)
        }
        refreshScreen()
        let bounds = activityBounds
        let x = min(max(point.x - grabOffset.x, bounds.minX), max(bounds.minX, bounds.maxX - windowWidth))
        let y = min(max(point.y - grabOffset.y, bounds.minY), max(bounds.minY, bounds.maxY - windowHeight))
        origin = CGPoint(x: x, y: y)
        applyWindowPosition()
    }

    func petView(_ view: PetView, mouseUp event: NSEvent) {
        guard !isGameControlled else { return }
        let timestamp = ProcessInfo.processInfo.systemUptime
        now = max(now, timestamp)
        lastInteraction = timestamp
        isMousePressed = false

        if draggingStarted {
            activity = .falling
            velocity = releaseVelocity(at: timestamp)
            if abs(velocity.dx) < 8 { velocity.dx = 0 }
            if abs(velocity.dy) < 8 { velocity.dy = 0 }
            if hypot(velocity.dx, velocity.dy) > 260 {
                effects.spawnExclaim(at: headPoint)
            }
            speech.hide()
            draggingStarted = false
        } else if pressActivity != .falling, pressActivity != .dragging {
            react(clickCount: event.clickCount)
        }
    }

    func petView(_ view: PetView, rightMouseDown event: NSEvent) {
        guard let menu = contextMenuProvider?() else { return }
        now = max(now, ProcessInfo.processInfo.systemUptime)
        lastInteraction = now
        cancelIdleAction()
        isMousePressed = true
        defer {
            isMousePressed = false
            restorePresentation()
        }
        renderFrame(force: true)
        window.displayIfNeeded()
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    private func releaseVelocity(at timestamp: TimeInterval) -> CGVector {
        let recent = dragSamples.filter { timestamp - $0.time <= 0.12 }
        guard let first = recent.first, let last = recent.last else { return .zero }
        let elapsed = last.time - first.time
        guard elapsed > 0.016 else { return .zero }

        let maxSpeed: CGFloat = 1600
        let vx = min(max((last.point.x - first.point.x) / CGFloat(elapsed), -maxSpeed), maxSpeed)
        let vy = min(max((last.point.y - first.point.y) / CGFloat(elapsed), -maxSpeed), maxSpeed)
        return CGVector(dx: vx, dy: vy)
    }

    // MARK: - Helpers

    private func random(in range: ClosedRange<Double>) -> Double {
        range.lowerBound == range.upperBound
            ? range.lowerBound
            : Double.random(in: range)
    }

    private static func resolveScale(_ value: Int, pack: PetPack) -> Int {
        pack.scalePresets.contains(value) ? value : pack.defaultScale
    }

    private static func firstSpeechDelay(_ speech: ResolvedSpeech) -> TimeInterval {
        guard speech.enabled else { return 0 }
        return min(12, max(4, speech.every.lowerBound))
    }
}
