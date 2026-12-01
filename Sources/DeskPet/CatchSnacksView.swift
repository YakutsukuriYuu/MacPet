import AppKit
import ImageIO

/// The full-screen panel only paints; all clickable controls live in a separate small panel.
final class CatchSnacksPanel: NSPanel {
    init(frame: NSRect, levelOffset: Int, clickThrough: Bool) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + levelOffset)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = clickThrough
        isMovable = false
        isMovableByWindowBackground = false
        animationBehavior = .none
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class CatchSnacksView: NSView {
    private struct Feedback {
        let text: String
        let point: CGPoint
        let startedAt: TimeInterval
        let bonus: Bool
    }

    private var items: [CatchSnacksGame.Item] = []
    private var feedback: [Feedback] = []
    private var timestamp: TimeInterval = 0
    private var snackImage: CGImage?
    private var bonusImage: CGImage?
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(snackURL: URL?, bonusURL: URL?) {
        snackImage = Self.loadImage(snackURL)
        bonusImage = Self.loadImage(bonusURL)
    }

    func show(items: [CatchSnacksGame.Item], at timestamp: TimeInterval) {
        self.items = items
        self.timestamp = timestamp
        feedback.removeAll { timestamp - $0.startedAt >= 0.8 }
        needsDisplay = true
    }

    func addFeedback(points: Int, combo: Int, bonus: Bool, at point: CGPoint,
                     timestamp: TimeInterval) {
        let text = combo > 1 ? "+\(points)  \(combo) 连击" : "+\(points)"
        feedback.append(Feedback(text: text, point: point, startedAt: timestamp, bonus: bonus))
    }

    func clear() {
        items.removeAll()
        feedback.removeAll()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        // Transparent buffered windows must erase their previous frame, even when now empty.
        context.clear(bounds)
        context.saveGState()
        context.setShouldAntialias(false)
        context.interpolationQuality = .none
        for item in items {
            let bonus = item.kind == .bonus
            let size: CGFloat = bonus ? 36 : 32
            let rect = CGRect(x: (CGFloat(item.x) - size / 2).rounded(),
                              y: (CGFloat(item.y) - size / 2).rounded(), width: size, height: size)
            if let image = bonus ? bonusImage : snackImage {
                let ratio = CGFloat(image.width) / CGFloat(max(1, image.height))
                let drawSize = ratio >= 1
                    ? CGSize(width: size, height: size / ratio)
                    : CGSize(width: size * ratio, height: size)
                let imageRect = CGRect(x: (rect.midX - drawSize.width / 2).rounded(),
                                       y: (rect.midY - drawSize.height / 2).rounded(),
                                       width: drawSize.width, height: drawSize.height)
                context.draw(image, in: imageRect)
            } else {
                CatchSnacksArt.draw(bonus: bonus, in: rect, context: context)
            }
        }
        context.restoreGState()
        for value in feedback {
            let age = max(0, timestamp - value.startedAt)
            let alpha = CGFloat(max(0, 1 - age / 0.8))
            let color = value.bonus
                ? NSColor(calibratedRed: 0.65, green: 0.36, blue: 0.03, alpha: alpha)
                : NSColor(calibratedRed: 0.35, green: 0.22, blue: 0.13, alpha: alpha)
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(calibratedWhite: 1, alpha: alpha)
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.shadowBlurRadius = 2
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .bold),
                .foregroundColor: color, .shadow: shadow,
            ]
            let text = value.text as NSString
            let size = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: value.point.x - size.width / 2,
                                  y: value.point.y + 28 + CGFloat(age) * 42),
                      withAttributes: attributes)
        }
    }

    private static func loadImage(_ url: URL?) -> CGImage? {
        guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

final class CatchSnacksHUDView: NSView {
    var onEnd: (() -> Void)?
    var onReplay: (() -> Void)?
    var onClose: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "接零食")
    private let timeLabel = NSTextField(labelWithString: "准备 3")
    private let scoreLabel = NSTextField(labelWithString: "0 分")
    private let detailLabel = NSTextField(labelWithString: "连击 0")
    private let hintLabel = NSTextField(labelWithString: "移动鼠标，带我接住零食")
    private let endButton = CatchHUDButton("结束本局")
    private let replayButton = CatchHUDButton("再来一局")
    private let closeButton = CatchHUDButton("关闭")
    private var showingResult = false
    private var countdownVisible = true

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let ink = NSColor(calibratedRed: 0.28, green: 0.20, blue: 0.15, alpha: 1)
        let secondary = NSColor(calibratedRed: 0.51, green: 0.39, blue: 0.29, alpha: 1)
        for label in [titleLabel, timeLabel, scoreLabel, detailLabel, hintLabel] {
            label.textColor = ink
            label.isSelectable = false
            label.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        timeLabel.alignment = .right
        scoreLabel.font = .monospacedDigitSystemFont(ofSize: 23, weight: .bold)
        detailLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        detailLabel.textColor = secondary
        detailLabel.alignment = .right
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = secondary
        for button in [endButton, replayButton, closeButton] {
            button.target = self
            addSubview(button)
        }
        endButton.action = #selector(endRound)
        replayButton.action = #selector(replay)
        closeButton.action = #selector(closeResult)
        replayButton.isHidden = true
        closeButton.isHidden = true
        setAccessibilityLabel("接零食小游戏")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        let width = bounds.width
        titleLabel.frame = NSRect(x: 42, y: 75, width: max(80, width - 184), height: 18)
        timeLabel.frame = NSRect(x: width - 132, y: 75, width: 114, height: 18)
        scoreLabel.frame = NSRect(x: 18, y: 39, width: max(90, width * 0.48 - 18), height: 31)
        detailLabel.frame = NSRect(x: width * 0.48, y: 46, width: width * 0.52 - 18, height: 18)
        let reserved: CGFloat = showingResult ? 182 : 114
        hintLabel.frame = NSRect(x: 18, y: 15, width: max(0, width - reserved - 18), height: 16)
        endButton.frame = NSRect(x: width - 106, y: 10, width: 92, height: 25)
        replayButton.frame = NSRect(x: width - 174, y: 10, width: 92, height: 25)
        closeButton.frame = NSRect(x: width - 78, y: 10, width: 64, height: 25)
    }

    func showPlaying(score: Int, combo: Int, remaining: Double, countdown: Int?) {
        showingResult = false
        countdownVisible = countdown != nil
        titleLabel.stringValue = "接零食"
        timeLabel.stringValue = countdown.map { "准备 \($0)" } ?? "剩余 \(Int(ceil(max(0, remaining)))) 秒"
        scoreLabel.stringValue = "\(score) 分"
        detailLabel.stringValue = "连击 \(combo)"
        hintLabel.stringValue = countdown != nil ? "准备好，移动鼠标带我接零食" : "移动鼠标，金色零食有加分"
        endButton.isHidden = false
        replayButton.isHidden = true
        closeButton.isHidden = true
        needsLayout = true
        needsDisplay = true
    }

    func showResult(score: Int, best: Int, bestCombo: Int, isNewBest: Bool,
                    coins: Int = 0, completed: Bool = true) {
        showingResult = true
        countdownVisible = false
        titleLabel.stringValue = completed ? "本局结束" : "提前结束"
        timeLabel.stringValue = completed ? "+\(max(0, coins)) 金币" : "无金币"
        scoreLabel.stringValue = "\(score) 分"
        detailLabel.stringValue = isNewBest ? "新纪录 · \(best) 分" : "最高 \(best) 分"
        hintLabel.stringValue = "最高连击 \(bestCombo) · 8秒后收起"
        endButton.isHidden = true
        replayButton.isHidden = false
        closeButton.isHidden = false
        needsLayout = true
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        let rect = bounds.insetBy(dx: 1, dy: 1)
        NSColor(calibratedRed: 1, green: 0.97, blue: 0.89, alpha: 0.98).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10).fill()
        NSColor(calibratedRed: 0.72, green: 0.56, blue: 0.36, alpha: 0.7).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10).stroke()
        context.saveGState()
        context.setShouldAntialias(false)
        CatchSnacksArt.draw(bonus: showingResult, in: CGRect(x: 17, y: 76, width: 17, height: 17),
                            context: context)
        context.setFillColor(NSColor(calibratedRed: 0.85, green: 0.66, blue: 0.35, alpha: 0.6).cgColor)
        context.fill(CGRect(x: 18, y: 35, width: max(0, bounds.width - 36), height: 1))
        if countdownVisible {
            for x in 0..<3 {
                context.fill(CGRect(x: bounds.width - 13, y: CGFloat(45 + x * 5), width: 2, height: 2))
            }
        }
        context.restoreGState()
    }

    @objc private func endRound() { onEnd?() }
    @objc private func replay() { onReplay?() }
    @objc private func closeResult() { onClose?() }
}

/// Nonactivating HUD panels dim standard buttons; draw a self-contained pill instead.
private final class CatchHUDButton: NSButton {
    private let ink = NSColor(calibratedRed: 0.28, green: 0.20, blue: 0.15, alpha: 1)

    init(_ title: String) {
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        setButtonType(.momentaryChange)
        font = .systemFont(ofSize: 12, weight: .semibold)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isOpaque: Bool { false }

    // The HUD panel never becomes key; still deliver the first click to the button.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        let fill = isHighlighted
            ? NSColor(calibratedRed: 0.93, green: 0.82, blue: 0.64, alpha: 1)
            : NSColor(calibratedRed: 1, green: 0.99, blue: 0.94, alpha: 1)
        fill.setFill()
        path.fill()
        NSColor(calibratedRed: 0.72, green: 0.56, blue: 0.36, alpha: 0.85).setStroke()
        path.lineWidth = 1
        path.stroke()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? .systemFont(ofSize: 12),
            .foregroundColor: ink,
        ]
        let text = title as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(
            at: CGPoint(x: (bounds.width - size.width) / 2,
                        y: (bounds.height - size.height) / 2),
            withAttributes: attributes
        )
    }
}

private enum CatchSnacksArt {
    private static let cookie = [
        "...bbbbb...", "..bcccccbb.", ".bccclccccb", "bcclcccclcb", "bcccccccccb",
        "bcclccclccb", "bcccccccccb", ".bcclccccb.", ".bccccclcb.", "..bbcccbb..", "....bbb....",
    ]
    private static let star = [
        ".....b.....", "....bgb....", "....bgb....", "bbbbgggbbbb", ".bgggwgggb.",
        "..bgggggb..", "..bgggggb..", "..bgggggb..", ".bggbbbggb.", ".bbb...bbb.", "...........",
    ]
    private static let palette: [Character: NSColor] = [
        "b": NSColor(calibratedRed: 0.54, green: 0.32, blue: 0.12, alpha: 1),
        "c": NSColor(calibratedRed: 0.94, green: 0.70, blue: 0.37, alpha: 1),
        "l": NSColor(calibratedRed: 0.39, green: 0.22, blue: 0.12, alpha: 1),
        "g": NSColor(calibratedRed: 1, green: 0.81, blue: 0.22, alpha: 1),
        "w": NSColor(calibratedRed: 1, green: 0.98, blue: 0.75, alpha: 1),
    ]

    static func draw(bonus: Bool, in rect: CGRect, context: CGContext) {
        let grid = bonus ? star : cookie
        let unit = max(1, (min(rect.width, rect.height) / 11).rounded())
        let startX = (rect.midX - 11 * unit / 2).rounded()
        let startY = (rect.midY - 11 * unit / 2).rounded()
        for (row, text) in grid.enumerated() {
            for (column, pixel) in text.enumerated() {
                guard let color = palette[pixel] else { continue }
                context.setFillColor(color.cgColor)
                context.fill(CGRect(x: startX + CGFloat(column) * unit,
                                    y: startY + CGFloat(10 - row) * unit,
                                    width: unit, height: unit))
            }
        }
    }
}
