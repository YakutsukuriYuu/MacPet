import SwiftUI

/// Only intercept gameplay keys in this window. Other apps keep their normal shortcuts.
private final class ArcadeWindow: NSWindow {
    weak var session: ArcadeSession?

    override func sendEvent(_ event: NSEvent) {
        guard let session, event.type == .keyDown || event.type == .keyUp,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            return super.sendEvent(event)
        }
        if event.type == .keyUp {
            if event.keyCode == 49 { session.input(.release); return }
            return super.sendEvent(event)
        }
        switch event.keyCode {
        case 49, 36, 53, 35:
            guard !event.isARepeat else { return }
        default: return super.sendEvent(event)
        }
        switch event.keyCode {
        case 53, 35:
            if session.phase == .paused { session.play() } else { session.pause() }
        default:
            if session.phase != .running { session.play() }
            else if event.keyCode == 49 { session.input(.action) }
        }
    }

    override func resignKey() {
        session?.pause()
        super.resignKey()
    }
}

final class ArcadeController: NSObject, NSWindowDelegate {
    private let economy: EconomyStore
    private let window = ArcadeWindow(contentRect: CGRect(x: 0, y: 0, width: 752, height: 506),
                                      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
    private var sessions: [ArcadeTitle: ArcadeSession] = [:]
    private var currentPack: PetPack?

    init(economy: EconomyStore) {
        self.economy = economy
        super.init()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.level = .floating
        window.center()
    }

    func show(_ title: ArcadeTitle, pack: PetPack) {
        window.session?.pause()
        if currentPack?.id != pack.id || currentPack?.url != pack.url { sessions.removeAll() }
        currentPack = pack
        let session = sessions[title] ?? ArcadeSession(title: title, pack: pack, economy: economy)
        sessions[title] = session
        window.title = "MacPet · \(pack.displayName)的游戏室"
        window.session = session
        window.contentView = NSHostingView(rootView: ArcadeView(session: session, economy: economy) { [weak self] choice in
            self?.show(choice, pack: pack)
        })
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    func suspend() {
        window.session?.pause()
        window.orderOut(nil)
    }

    /// A character change invalidates all retained sprites and rounds.
    func prepareForPackChange() -> Bool {
        window.session?.pause()
        let active = sessions.values.filter { $0.phase == .paused }
        if !active.isEmpty {
            let alert = NSAlert()
            alert.messageText = "结束还没玩完的游戏？"
            let names = active.map { $0.title.name }.sorted().joined(separator: "、")
            alert.informativeText = "切换或重新加载角色会清除「\(names)」的本局进度，未完成的对局不会获得金币。"
            alert.addButton(withTitle: "保留进度")
            alert.addButton(withTitle: "结束并继续")
            guard alert.runModal() == .alertSecondButtonReturn else { return false }
        }
        clear()
        return true
    }

    func clear() {
        suspend()
        window.contentView = nil
        sessions.removeAll()
        currentPack = nil
    }

    func windowWillClose(_ notification: Notification) { window.session?.pause() }
    func windowWillMiniaturize(_ notification: Notification) { window.session?.pause() }
}

private struct ArcadeView: View {
    @ObservedObject var session: ArcadeSession
    @ObservedObject var economy: EconomyStore
    let select: (ArcadeTitle) -> Void
    private let mint = Color(red: 0.51, green: 0.94, blue: 0.79)
    private let night = Color(red: 0.066, green: 0.087, blue: 0.155)
    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(ArcadeTitle.allCases, id: \.self) { title in
                    let selected = title == session.title
                    Button { if !selected { select(title) } } label: {
                        Label(title.name, systemImage: title.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(selected ? night : .white.opacity(0.82))
                            .padding(.horizontal, 14).frame(height: 33)
                            .background(selected ? mint : Color.white.opacity(0.07), in: Capsule())
                    }
                }
                Spacer()
                Label("\(session.best)", systemImage: "trophy.fill").help("当前角色的最高分")
                Divider().frame(height: 16).padding(.horizontal, 6)
                Label("\(economy.coins)", systemImage: "circle.inset.filled").foregroundColor(.yellow).help("钱包金币")
            }.font(.system(size: 14, weight: .bold, design: .rounded)).frame(height: 58)
            scene
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 14) {
                        Text("\(session.game.score) 分").foregroundColor(mint).monospacedDigit()
                        Text(session.game.status)
                    }.font(.system(size: 16, weight: .bold))
                    Text(session.title.hint).font(.system(size: 13)).foregroundColor(.white.opacity(0.8))
                }
                Spacer(minLength: 4)
                if session.phase == .paused {
                    Button { confirmReset = true } label: { Image(systemName: "arrow.counterclockwise").frame(width: 30, height: 38) }
                        .help("放弃本局并重置")
                }
                Button {
                    if session.phase == .running { session.pause() } else { session.play() }
                } label: {
                    Label(buttonTitle, systemImage: session.phase == .running ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold)).frame(width: 110, height: 38)
                        .foregroundColor(night).background(mint, in: Capsule())
                }.help("空格开始，Esc 暂停或继续")
            }.frame(height: 80)
        }
        .frame(width: 720).padding(.horizontal, 16).padding(.bottom, 8)
        .buttonStyle(.plain).foregroundColor(.white).background(night)
        .alert("放弃本局？", isPresented: $confirmReset) {
            Button("取消", role: .cancel) {}
            Button("重置", role: .destructive) { session.reset() }
        } message: { Text("本局分数和金币不会保留。") }
    }

    private var buttonTitle: String {
        switch session.phase {
        case .ready: return "开始游戏"
        case .running: return "暂停"
        case .paused: return "继续游戏"
        case .result: return "再玩一局"
        }
    }

    private var scene: some View {
        ZStack {
            if let image = session.background {
                Image(nsImage: image).resizable().interpolation(.none)
            }
            Canvas { context, _ in session.game.draw(&context, pet: session.pet) }
            if session.phase == .paused || session.phase == .result {
                night.opacity(0.63)
                VStack(spacing: 12) {
                    if session.phase == .result {
                        Text(session.newBest ? "刷新纪录！" : "本局结束").foregroundColor(mint)
                        Text("\(session.game.score) 分").font(.system(size: 42, weight: .heavy, design: .rounded))
                        Text("获得 \(session.coins) 金币   ·   最高 \(session.best) 分").foregroundColor(.yellow)
                    } else {
                        Text("游戏已暂停").font(.title.bold())
                        Text("按空格继续").foregroundColor(mint)
                    }
                }.font(.headline)
            }
            ArcadePointer(session: session)
        }.frame(width: 720, height: 360).clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct ArcadePointer: NSViewRepresentable {
    let session: ArcadeSession
    func makeNSView(context: Context) -> Surface { Surface() }
    func updateNSView(_ view: Surface, context: Context) { view.session = session }

    final class Surface: NSView {
        weak var session: ArcadeSession?
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited], owner: self))
        }
        override func mouseDown(with event: NSEvent) {
            guard let session else { return }
            if session.phase == .ready { session.play() }
            session.input(.press(convert(event.locationInWindow, from: nil)))
        }
        override func mouseMoved(with event: NSEvent) { session?.input(.move(convert(event.locationInWindow, from: nil))) }
        override func mouseExited(with event: NSEvent) { session?.input(.move(CGPoint(x: -1, y: -1))) }
        override func mouseUp(with event: NSEvent) { session?.input(.release) }
    }
}
