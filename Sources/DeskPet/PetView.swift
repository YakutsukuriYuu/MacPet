import AppKit
import CoreGraphics

protocol PetViewDelegate: AnyObject {
    func petView(_ view: PetView, mouseDown event: NSEvent)
    func petView(_ view: PetView, mouseDragged event: NSEvent)
    func petView(_ view: PetView, mouseUp event: NSEvent)
    func petView(_ view: PetView, rightMouseDown event: NSEvent)
}

/// Draws one pre-scaled pixel frame, nearest-neighbour, and forwards mouse events.
final class PetView: NSView {
    weak var delegate: PetViewDelegate?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureBacking()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureBacking()
    }

    private func configureBacking() {
        // Keep the last frame when the transparent window moves or changes Space.
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
    }

    var cgImage: CGImage? {
        didSet { needsDisplay = true }
    }

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let cgImage, let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        context.setShouldAntialias(false)
        context.interpolationQuality = .none
        context.draw(cgImage, in: bounds)
    }

    override func mouseDown(with event: NSEvent) {
        delegate?.petView(self, mouseDown: event)
    }

    override func mouseDragged(with event: NSEvent) {
        delegate?.petView(self, mouseDragged: event)
    }

    override func mouseUp(with event: NSEvent) {
        delegate?.petView(self, mouseUp: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.petView(self, rightMouseDown: event)
    }
}
