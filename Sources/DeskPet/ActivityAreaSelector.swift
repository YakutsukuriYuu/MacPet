import AppKit

/// Local panel events only: no global keyboard or mouse monitors.
final class ActivityAreaSelector {
    private var panels: [NSPanel] = []
    private var flashes: [NSPanel] = []
    private var flashTimer: Timer?
    private var completion: ((ActivityArea) -> Void)?
    private var previousApp: NSRunningApplication?
    private var displayObserver: NSObjectProtocol?

    init() {
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, !self.panels.isEmpty || !self.flashes.isEmpty else { return }
            self.cancel()
        }
    }

    func start(minimumSize: CGSize, onSelect: @escaping (ActivityArea) -> Void) {
        cancel()
        previousApp = NSWorkspace.shared.frontmostApplication
        completion = onSelect
        for screen in NSScreen.screens {
            let panel = AreaSelectionPanel(contentRect: screen.visibleFrame,
                                           styleMask: [.borderless], backing: .buffered, defer: false)
            configure(panel)
            let view = AreaSelectionView(frame: CGRect(origin: .zero, size: screen.visibleFrame.size))
            view.minimumSize = minimumSize
            view.onCancel = { [weak self] in self?.cancel() }
            view.onSelect = { [weak self] rect in
                let number = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
                let area = ActivityArea(screenNumber: number, rectangle: rect.offsetBy(
                    dx: screen.visibleFrame.minX, dy: screen.visibleFrame.minY
                ), screenFrame: screen.visibleFrame)
                guard area.isValid else { return }
                self?.finish(area)
            }
            panel.contentView = view
            panel.initialFirstResponder = view
            panels.append(panel)
            panel.orderFrontRegardless()
        }
        guard !panels.isEmpty else { cancel(); return }
        NSApp.activate(ignoringOtherApps: true)
        let mouse = NSEvent.mouseLocation
        let active = panels.first(where: { $0.frame.contains(mouse) }) ?? panels.first
        active?.makeKeyAndOrderFront(nil)
    }

    func cancel() {
        completion = nil
        clearSelection()
        flashTimer?.invalidate()
        flashTimer = nil
        flashes.forEach { $0.orderOut(nil); $0.close() }
        flashes.removeAll()
    }

    func show(area: ActivityArea, petSize: CGSize) {
        cancel()
        let screens = NSScreen.screens
        let screen = screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == area.screenNumber
        } ?? NSScreen.main ?? screens.first
        guard let screen else { return }
        let rect = area.displayRect(in: screen.visibleFrame, minimumSize: petSize)
        guard !rect.isEmpty else { return }
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        configure(panel)
        panel.ignoresMouseEvents = true
        let border = NSView(frame: CGRect(origin: .zero, size: rect.size))
        border.wantsLayer = true
        border.layer?.borderColor = NSColor.systemYellow.cgColor
        border.layer?.borderWidth = 3
        border.layer?.cornerRadius = 4
        panel.contentView = border
        flashes = [panel]
        panel.orderFrontRegardless()
        let timer = Timer(timeInterval: 2, repeats: false) { [weak self] _ in
            self?.flashes.forEach { $0.orderOut(nil); $0.close() }
            self?.flashes.removeAll()
            self?.flashTimer = nil
        }
        flashTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func configure(_ panel: NSPanel) {
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true
    }

    private func finish(_ area: ActivityArea) {
        let callback = completion
        completion = nil
        clearSelection()
        callback?(area)
    }

    private func clearSelection() {
        panels.forEach { $0.orderOut(nil); $0.close() }
        panels.removeAll()
        NSCursor.arrow.set()
        if let previousApp, previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate(options: [])
        }
        previousApp = nil
    }

    deinit {
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }
        flashTimer?.invalidate()
        panels.forEach { $0.orderOut(nil); $0.close() }
        flashes.forEach { $0.orderOut(nil); $0.close() }
        if !panels.isEmpty { NSCursor.arrow.set() }
        if let previousApp, previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate(options: [])
        }
    }
}

private final class AreaSelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class AreaSelectionView: NSView {
    var minimumSize = CGSize.zero
    var onSelect: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?
    private var startPoint: CGPoint?
    private var selection: CGRect?
    private var tooSmall = false

    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
        startPoint = clipped(convert(event.locationInWindow, from: nil))
        selection = nil
        tooSmall = false
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startPoint else { return }
        let point = clipped(convert(event.locationInWindow, from: nil))
        selection = CGRect(x: min(startPoint.x, point.x), y: min(startPoint.y, point.y),
                           width: abs(point.x - startPoint.x), height: abs(point.y - startPoint.y))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard startPoint != nil else { return }
        mouseDragged(with: event)
        startPoint = nil
        guard let rect = selection, rect.width >= max(1, minimumSize.width),
              rect.height >= max(1, minimumSize.height) else {
            tooSmall = true
            selection = nil
            needsDisplay = true
            return
        }
        onSelect?(rect)
    }

    override func rightMouseDown(with event: NSEvent) { onCancel?() }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onCancel?() }
        else { super.keyDown(with: event) }
    }

    private func clipped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX),
                y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.clear(bounds)
        let mask = NSBezierPath(rect: bounds)
        if let selection { mask.appendRect(selection) }
        mask.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.45).setFill()
        mask.fill()
        if let selection {
            NSColor.systemYellow.setStroke()
            let border = NSBezierPath(rect: selection.insetBy(dx: 1, dy: 1))
            border.lineWidth = 2
            border.stroke()
        }
        let message = tooSmall ? "范围太小，请重新拖选 · Esc / 右键取消" : "拖选宠物活动范围 · 松手确认 · Esc / 右键取消"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18, weight: .medium), .foregroundColor: NSColor.white
        ]
        let text = message as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: max(12, (bounds.width - size.width) / 2), y: bounds.height - 64),
                  withAttributes: attributes)
    }
}
