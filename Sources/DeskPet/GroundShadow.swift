import AppKit
import CoreGraphics

/// Soft ground shadow in its own click-through window, behind the pet.
final class GroundShadow {
    private let panel: ShadowWindow
    private let view: ShadowView
    private var style = ResolvedShadow()

    init() {
        let size = NSSize(width: 1, height: 1)
        panel = ShadowWindow(size: size)
        view = ShadowView(frame: NSRect(origin: .zero, size: size))
        view.autoresizingMask = [.width, .height]
        view.shadowImage = Self.makeShadowImage(width: 256, height: 96)
        panel.contentView = view
        panel.orderOut(nil)
    }

    func configure(style: ResolvedShadow) {
        self.style = style
        if !style.enabled, panel.isVisible {
            panel.orderOut(nil)
        }
    }

    func update(
        petOrigin: CGPoint,
        petWidth: CGFloat,
        floorY: CGFloat,
        scale: Int,
        petVisible: Bool
    ) {
        guard petVisible, style.enabled else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }

        let centerX = petOrigin.x + petWidth / 2
        let lift = max(0, petOrigin.y - floorY)
        let reference = 220.0 + CGFloat(scale) * 10
        let closeness = max(0, min(1, 1 - lift / reference))

        let targetWidth = CGFloat(style.width) * CGFloat(scale) * (0.58 + 0.42 * closeness)
        let targetHeight = CGFloat(style.height) * CGFloat(scale) * (0.60 + 0.40 * closeness)
        // Keep the original fade ratio, with the configured opacity at ground level.
        let targetAlpha = CGFloat(style.opacity) * ((0.22 + 0.40 * closeness) / 0.62)

        let padding = ShadowView.padding
        let size = NSSize(
            width: ceil(targetWidth) + 2 * padding,
            height: ceil(targetHeight) + 2 * padding
        )
        let frame = NSRect(
            x: centerX - size.width / 2,
            y: floorY - padding,
            width: size.width,
            height: size.height
        )
        if panel.frame != frame {
            panel.setFrame(frame, display: false)
        }

        if view.shadowWidth != targetWidth
            || view.shadowHeight != targetHeight
            || view.intensity != targetAlpha {
            view.shadowWidth = targetWidth
            view.shadowHeight = targetHeight
            view.intensity = targetAlpha
            view.needsDisplay = true
        }

        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        if panel.isVisible { panel.orderOut(nil) }
    }

    private static func makeShadowImage(width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.saveGState()
        context.addEllipse(in: CGRect(x: 2, y: 2, width: width - 4, height: height - 4))
        context.clip()

        let dark = CGColor(red: 0.16, green: 0.10, blue: 0.08, alpha: 0.55)
        let clear = CGColor(red: 0.16, green: 0.10, blue: 0.08, alpha: 0.0)
        let colors = [dark, clear] as CFArray
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors,
            locations: [0, 1]
        ) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: CGFloat(height)),
                options: []
            )
        }
        context.restoreGState()
        return context.makeImage()
    }
}

private final class ShadowView: NSView {
    static let padding: CGFloat = 4

    var shadowImage: CGImage?
    var shadowWidth: CGFloat = 100
    var shadowHeight: CGFloat = 24
    var intensity: CGFloat = 0.3

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let shadowImage, let context = NSGraphicsContext.current?.cgContext else { return }
        let rect = CGRect(
            x: (bounds.width - shadowWidth) / 2,
            y: Self.padding,
            width: shadowWidth,
            height: shadowHeight
        )
        context.setAlpha(intensity)
        context.interpolationQuality = .high
        context.draw(shadowImage, in: rect)
    }
}

private final class ShadowWindow: NSPanel {
    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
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
