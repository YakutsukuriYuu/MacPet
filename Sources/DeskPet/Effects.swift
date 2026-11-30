import AppKit
import CoreGraphics

enum ParticleKind: Hashable {
    case heart
    case zzz
    case dust
    case sweat
    case exclaim
    case sparkle
}

private struct Particle {
    let kind: ParticleKind
    var position: CGPoint
    var velocity: CGVector
    var age: TimeInterval = 0
    let lifetime: TimeInterval
    let size: CGFloat
    let gravity: CGFloat
    let drag: CGFloat

    var alpha: CGFloat {
        let t = min(1, max(0, age / lifetime))
        let fadeIn = min(1, CGFloat(age / 0.07))
        let fadeOut = t < 0.72 ? 1 : max(0, (1 - t) / 0.28)
        return fadeIn * fadeOut
    }
}

private struct SpriteImages {
    let main: CGImage
    let shadow: CGImage
    let width: Int
    let height: Int
}

/// Screen-wide, click-through particle layer that floats above the pet.
final class EffectsController {
    private let window: EffectsWindow
    private let view: EffectsView
    private var scale: Int
    private var style = ResolvedEffects()

    init(scale: Int) {
        self.scale = scale
        let frame = EffectsController.unionFrame()
        window = EffectsWindow(frame: frame)
        view = EffectsView(frame: NSRect(origin: .zero, size: frame.size))
        window.contentView = view
        view.configure(style: style, scale: scale, backing: window.backingScaleFactor)
        window.orderOut(nil)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func setScale(_ scale: Int) {
        self.scale = scale
        view.configure(style: style, scale: scale, backing: window.backingScaleFactor)
    }

    func configure(style: ResolvedEffects) {
        self.style = style
        view.configure(style: style, scale: scale, backing: window.backingScaleFactor)
    }

    func setVisible(_ visible: Bool) {
        if !visible {
            view.clear()
            window.orderOut(nil)
        }
    }

    func clear() {
        view.clear()
        window.orderOut(nil)
    }

    @objc private func screenParametersChanged() {
        view.clear()
        updateLayout()
    }

    private func updateLayout() {
        let frame = EffectsController.unionFrame()
        window.setFrame(frame, display: false)
        view.frame = NSRect(origin: .zero, size: frame.size)
        view.configure(style: style, scale: scale, backing: window.backingScaleFactor)
    }

    private static func unionFrame() -> NSRect {
        let screens = NSScreen.screens
        guard var union = screens.first?.frame else { return .zero }
        for screen in screens.dropFirst() {
            union = union.union(screen.frame)
        }
        return union
    }

    // MARK: - Spawns

    func spawnHearts(at point: CGPoint) {
        guard style.hearts.enabled else { return }
        for _ in 0..<Int.random(in: 3...5) {
            view.add(
                Particle(
                    kind: .heart,
                    position: .zero,
                    velocity: CGVector(
                        dx: .random(in: -38...38),
                        dy: .random(in: 55...95)
                    ),
                    lifetime: .random(in: 0.9...1.3),
                    size: .random(in: 0.85...1.1),
                    gravity: -14,
                    drag: 0.5
                ),
                screenPoint: CGPoint(
                    x: point.x + .random(in: -12...12),
                    y: point.y + .random(in: -4...10)
                )
            )
        }
    }

    func spawnZzz(at point: CGPoint) {
        guard style.zzz.enabled else { return }
        view.add(
            Particle(
                kind: .zzz,
                position: .zero,
                velocity: CGVector(dx: 9, dy: 20),
                lifetime: 1.7,
                size: .random(in: 1.05...1.25),
                gravity: 0,
                drag: 0.2
            ),
            screenPoint: point
        )
    }

    func spawnDust(at point: CGPoint) {
        guard style.dust.enabled else { return }
        for _ in 0..<10 {
            view.add(
                Particle(
                    kind: .dust,
                    position: .zero,
                    velocity: CGVector(
                        dx: .random(in: -60...60),
                        dy: .random(in: 12...55)
                    ),
                    lifetime: .random(in: 0.4...0.6),
                    size: .random(in: 0.65...1.0),
                    gravity: 240,
                    drag: 1.6
                ),
                screenPoint: CGPoint(
                    x: point.x + .random(in: -10...10),
                    y: point.y + .random(in: 0...3)
                )
            )
        }
    }

    func spawnSweat(at point: CGPoint) {
        guard style.sweat.enabled else { return }
        view.add(
            Particle(
                kind: .sweat,
                position: .zero,
                velocity: CGVector(dx: .random(in: -25...25), dy: .random(in: 10...35)),
                lifetime: 0.7,
                size: 0.75,
                gravity: 380,
                drag: 0.8
            ),
            screenPoint: point
        )
    }

    func spawnExclaim(at point: CGPoint) {
        guard style.exclaim.enabled else { return }
        view.add(
            Particle(
                kind: .exclaim,
                position: .zero,
                velocity: CGVector(dx: 0, dy: 8),
                lifetime: 0.55,
                size: 1.0,
                gravity: 0,
                drag: 0.5
            ),
            screenPoint: point
        )
    }

    func spawnSparkles(at point: CGPoint) {
        guard style.sparkles.enabled else { return }
        for _ in 0..<4 {
            view.add(
                Particle(
                    kind: .sparkle,
                    position: .zero,
                    velocity: CGVector(
                        dx: .random(in: -70...70),
                        dy: .random(in: 20...75)
                    ),
                    lifetime: .random(in: 0.4...0.65),
                    size: .random(in: 0.55...0.8),
                    gravity: 160,
                    drag: 1.2
                ),
                screenPoint: point
            )
        }
    }
}

private final class EffectsView: NSView {
    private var particles: [Particle] = []
    private var sprites: [ParticleKind: SpriteImages] = [:]
    private var timer: Timer?
    private var lastTick: TimeInterval = 0
    private var baseScale = 4
    private var style = ResolvedEffects()

    override var isOpaque: Bool { false }

    func configure(style: ResolvedEffects, scale: Int, backing: CGFloat) {
        self.style = style
        baseScale = scale
        let pixelScale = max(1, Int((CGFloat(scale) * backing).rounded()))
        sprites = EffectArt.images(pixelScale: pixelScale, styles: style)
    }

    func clear() {
        particles.removeAll()
        timer?.invalidate()
        timer = nil
        window?.orderOut(nil)
        needsDisplay = true
    }

    func add(_ particle: Particle, screenPoint: CGPoint) {
        guard let window else { return }
        var particle = particle
        particle.position = window.convertPoint(fromScreen: screenPoint)
        particles.append(particle)

        if timer == nil {
            lastTick = ProcessInfo.processInfo.systemUptime
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
            timer.tolerance = 0
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        window.orderFrontRegardless()
        needsDisplay = true
    }

    private func tick() {
        let timestamp = ProcessInfo.processInfo.systemUptime
        let dt = min(max(timestamp - lastTick, 0), 0.05)
        lastTick = timestamp

        for index in particles.indices {
            particles[index].age += dt
            particles[index].position.x += particles[index].velocity.dx * CGFloat(dt)
            particles[index].position.y += particles[index].velocity.dy * CGFloat(dt)
            particles[index].velocity.dy -= particles[index].gravity * CGFloat(dt)
            let damp = exp(-particles[index].drag * CGFloat(dt))
            particles[index].velocity.dx *= damp
            particles[index].velocity.dy *= damp
        }
        particles.removeAll { $0.age >= $0.lifetime }

        needsDisplay = true

        if particles.isEmpty {
            timer?.invalidate()
            timer = nil
            window?.orderOut(nil)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !particles.isEmpty, let context = NSGraphicsContext.current?.cgContext else { return }
        context.setShouldAntialias(false)
        context.interpolationQuality = .none

        for particle in particles {
            guard let sprite = sprites[particle.kind] else { continue }
            let alpha = particle.alpha
            guard alpha > 0.01 else { continue }

            let pointWidth = CGFloat(sprite.width * baseScale) * particle.size
            let pointHeight = CGFloat(sprite.height * baseScale) * particle.size
            let rect = CGRect(
                x: particle.position.x - pointWidth / 2,
                y: particle.position.y - pointHeight / 2,
                width: pointWidth,
                height: pointHeight
            )

            let shadowOffset = -CGFloat(baseScale) * 0.28
            context.setAlpha(alpha * 0.22)
            context.draw(
                sprite.shadow,
                in: rect.offsetBy(dx: shadowOffset, dy: shadowOffset)
            )

            context.setAlpha(alpha)
            context.draw(sprite.main, in: rect)
        }
    }
}

private enum EffectArt {
    private static let white = PixelColor(r: 255, g: 255, b: 255, a: 255)
    private static let dark = PixelColor(r: 58, g: 42, b: 36, a: 255)

    private static let mainCharacter: [ParticleKind: Character] = [
        .heart: "h",
        .zzz: "l",
        .dust: "u",
        .sweat: "b",
        .exclaim: "y",
        .sparkle: "g",
    ]

    private static let defaultTint: [ParticleKind: RGBColor] = [
        .heart: RGBColor(r: 229, g: 82, b: 110),
        .zzz: RGBColor(r: 255, g: 235, b: 205),
        .dust: RGBColor(r: 172, g: 150, b: 128),
        .sweat: RGBColor(r: 126, g: 200, b: 227),
        .exclaim: RGBColor(r: 255, g: 196, b: 84),
        .sparkle: RGBColor(r: 255, g: 226, b: 140),
    ]

    private static let grids: [ParticleKind: [String]] = [
        .heart: [
            ".hh.hh.",
            "hhwhhhh",
            "hhhhhhh",
            ".hhhhh.",
            "..hhh..",
        ],
        .zzz: [
            "lllll",
            "...l.",
            "..l..",
            ".l...",
            "lllll",
        ],
        .dust: [
            "..u..",
            ".uuu.",
            "uuuuu",
            ".uuu.",
            "..u..",
        ],
        .sweat: [
            ".b.",
            "bwb",
            "bbb",
            "bbb",
            ".b.",
        ],
        .exclaim: [
            ".y.",
            ".y.",
            ".y.",
            ".y.",
            "...",
            ".y.",
            ".y.",
        ],
        .sparkle: [
            "..g..",
            ".ggg.",
            "ggggg",
            ".ggg.",
            "..g..",
        ],
    ]

    static func images(pixelScale: Int, styles: ResolvedEffects) -> [ParticleKind: SpriteImages] {
        var result: [ParticleKind: SpriteImages] = [:]
        for (kind, grid) in grids {
            guard let mainCharacter = mainCharacter[kind],
                  let tint = tint(for: kind, styles: styles) else {
                continue
            }
            let palette: [Character: PixelColor] = [
                "d": dark,
                "w": white,
                mainCharacter: tint,
            ]
            guard let main = makeImage(grid: grid, palette: palette, scale: pixelScale),
                  let shadow = makeImage(grid: grid, palette: ["d": dark], scale: pixelScale) else {
                continue
            }
            result[kind] = SpriteImages(
                main: main,
                shadow: shadow,
                width: grid.first?.count ?? 0,
                height: grid.count
            )
        }
        return result
    }

    private static func tint(for kind: ParticleKind, styles: ResolvedEffects) -> PixelColor? {
        let color: RGBColor?
        switch kind {
        case .heart: color = styles.hearts.tint
        case .zzz: color = styles.zzz.tint
        case .dust: color = styles.dust.tint
        case .sweat: color = styles.sweat.tint
        case .exclaim: color = styles.exclaim.tint
        case .sparkle: color = styles.sparkles.tint
        }
        guard let resolved = color ?? defaultTint[kind] else { return nil }
        return PixelColor(r: resolved.r, g: resolved.g, b: resolved.b, a: 255)
    }

    private static func makeImage(
        grid: [String],
        palette: [Character: PixelColor],
        scale: Int
    ) -> CGImage? {
        guard let firstRow = grid.first, scale > 0 else { return nil }
        let width = firstRow.count * scale
        let height = grid.count * scale
        var data = [UInt8](repeating: 0, count: width * height * 4)

        for (y, row) in grid.enumerated() {
            let chars = Array(row)
            for x in 0..<chars.count {
                guard let color = palette[chars[x]], color.a > 0 else { continue }
                for dy in 0..<scale {
                    let rowStart = ((y * scale + dy) * width + x * scale) * 4
                    for dx in 0..<scale {
                        let index = rowStart + dx * 4
                        data[index] = color.r
                        data[index + 1] = color.g
                        data[index + 2] = color.b
                        data[index + 3] = color.a
                    }
                }
            }
        }

        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}

private final class EffectsWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        animationBehavior = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
