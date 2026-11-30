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
