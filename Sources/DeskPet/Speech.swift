import AppKit

/// A click-through speech bubble that follows the pet.
final class SpeechController {
    private let window: SpeechWindow
    private let view: SpeechView
    private var style = ResolvedSpeech()
    private var hideWorkItem: DispatchWorkItem?
    private(set) var isVisible = false

    init() {
        let initial = NSRect(x: 0, y: 0, width: 180, height: 64)
        window = SpeechWindow(frame: initial)
        view = SpeechView(frame: NSRect(origin: .zero, size: initial.size))
        window.contentView = view
        window.orderOut(nil)
    }

    func configure(_ style: ResolvedSpeech) {
        self.style = style
        hide()
    }

    /// The window's bottom edge is the tail tip, placed at `anchor`.
    func show(line: String, anchor: CGPoint, screenFrame: NSRect) {
        guard style.enabled, !line.isEmpty else { return }
        hideWorkItem?.cancel()
        window.orderOut(nil)

        let attributed = makeText(line)
        let maxTextWidth = max(40, style.maxWidth - 24)
        let textBounds = attributed.boundingRect(
            with: CGSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let bodyWidth = max(56, ceil(textBounds.width) + 24)
        let bodyHeight = ceil(textBounds.height) + 16
        let tailHeight: CGFloat = 10
        let size = NSSize(width: bodyWidth, height: bodyHeight + tailHeight)

        view.configure(
            text: attributed,
            bodySize: CGSize(width: bodyWidth, height: bodyHeight),
            tailHeight: tailHeight,
            colors: style.bubble
        )
        view.frame = NSRect(origin: .zero, size: size)
        window.setContentSize(size)
        window.setFrameOrigin(CGPoint(x: 0, y: 0))

        isVisible = true
        position(anchor: anchor, screenFrame: screenFrame)
        window.alphaValue = 0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            window.animator().alphaValue = 1
        }

        let item = DispatchWorkItem { [weak self] in self?.hide() }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + style.duration, execute: item)
    }

    func updatePosition(anchor: CGPoint, screenFrame: NSRect) {
        guard isVisible else { return }
        position(anchor: anchor, screenFrame: screenFrame)
    }

    func hide() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        isVisible = false
        window.alphaValue = 1
        if window.isVisible {
            window.orderOut(nil)
        }
    }

    private func position(anchor: CGPoint, screenFrame: NSRect) {
        let size = window.frame.size
        let minX = screenFrame.minX + 4
        let maxX = max(minX, screenFrame.maxX - size.width - 4)
        let minY = screenFrame.minY + 4
        let maxY = max(minY, screenFrame.maxY - size.height - 4)

        let x = min(max(anchor.x - size.width / 2, minX), maxX)
        let y = min(max(anchor.y, minY), maxY)
        window.setFrameOrigin(CGPoint(x: x.rounded(), y: y.rounded()))
    }

    private func makeText(_ line: String) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        paragraph.lineBreakMode = .byWordWrapping

        let color = NSColor(
            calibratedRed: CGFloat(style.bubble.text.r) / 255,
            green: CGFloat(style.bubble.text.g) / 255,
            blue: CGFloat(style.bubble.text.b) / 255,
            alpha: 1
        )
        return NSAttributedString(string: line, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ])
    }
}

private final class SpeechView: NSView {
    private var text: NSAttributedString?
    private var bodySize: CGSize = .zero
    private var tailHeight: CGFloat = 10
    private var colors = SpeechBubbleStyle()

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    func configure(
        text: NSAttributedString,
        bodySize: CGSize,
        tailHeight: CGFloat,
        colors: SpeechBubbleStyle
    ) {
        self.text = text
        self.bodySize = bodySize
        self.tailHeight = tailHeight
        self.colors = colors
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let text else { return }
        NSGraphicsContext.current?.cgContext.clear(bounds)
        let width = bounds.width
        let height = bounds.height
        let bodyRect = CGRect(x: 2, y: 2, width: width - 4, height: bodySize.height - 2)
        let radius: CGFloat = 7

        let background = color(colors.background)
        let border = color(colors.border)

        let body = NSBezierPath(roundedRect: bodyRect, xRadius: radius, yRadius: radius)
        background.setFill()
        body.fill()
        border.setStroke()
        body.lineWidth = 2
        body.stroke()

        let midX = width / 2
        let tailTop = bodyRect.maxY - 2
        let tail = NSBezierPath()
        tail.move(to: CGPoint(x: midX - 7, y: tailTop))
        tail.line(to: CGPoint(x: midX, y: height - 2))
        tail.line(to: CGPoint(x: midX + 7, y: tailTop))
        tail.close()
        background.setFill()
        tail.fill()

        let sides = NSBezierPath()
        sides.move(to: CGPoint(x: midX - 7, y: tailTop))
        sides.line(to: CGPoint(x: midX, y: height - 2))
        sides.line(to: CGPoint(x: midX + 7, y: tailTop))
        border.setStroke()
        sides.lineWidth = 2
        sides.stroke()

        let textRect = bodyRect.insetBy(dx: 12, dy: 8)
        text.draw(
            with: textRect,
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
    }

    private func color(_ value: RGBColor) -> NSColor {
        NSColor(
            calibratedRed: CGFloat(value.r) / 255,
            green: CGFloat(value.g) / 255,
            blue: CGFloat(value.b) / 255,
            alpha: 1
        )
    }
}

private final class SpeechWindow: NSPanel {
    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 2)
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
