import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.petName).font(.title2.weight(.semibold))
                    Text("参数会立即生效，并按角色记住")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                section("宠物") {
                    HStack {
                        Text("大小")
                        Spacer()
                        Picker("", selection: Binding(get: { model.scale }, set: model.changeScale)) {
                            ForEach(model.scalePresets, id: \.self) { value in
                                Text(scaleLabel(value)).tag(value)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(width: 150)
                    }
                    HStack(spacing: 10) {
                        Button(model.isHidden ? "显示宠物" : "隐藏宠物") {
                            model.toggleVisibility()
                        }
                        Button("回到屏幕中央") {
                            model.recenter()
                        }
                    }
                }

                section("行为") {
                    sliderRow("走路速度", keyPath: \.walkSpeed, range: 20...120, suffix: " pt/s")
                    Toggle("日常小动作", isOn: binding(\.idleActionsEnabled))
                        .disabled(model.idleActionCount == 0)
                    Text(model.idleActionCount > 0 ? "闲下来时，偶尔播放角色的专属动作。" : "当前角色包没有配置日常动作。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("自动睡觉", isOn: binding(\.autoSleep))
                    if model.draft.autoSleep {
                        sliderRow("多久后睡", keyPath: \.sleepAfter, range: 30...300, suffix: " 秒")
                    }
                    sliderRow("跳跃力度", keyPath: \.jumpVelocity, range: 300...800, suffix: "")
                }

                section("说话") {
                    Toggle("启用说话", isOn: binding(\.speechEnabled))
                    if model.draft.speechEnabled {
                        sliderRow("最短间隔", keyPath: \.speechIntervalMin, range: 10...200, suffix: " 秒")
                        sliderRow("最长间隔", keyPath: \.speechIntervalMax, range: 20...300, suffix: " 秒")
                        sliderRow("气泡停留", keyPath: \.speechDuration, range: 1...8, suffix: " 秒", format: "%.1f")
                    }
                    Text("台词内容由角色包定义；这里调整开关和节奏。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                section("粒子特效") {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), alignment: .leading),
                            GridItem(.flexible(), alignment: .leading),
                        ],
                        alignment: .leading,
                        spacing: 8
                    ) {
                        Toggle("爱心", isOn: binding(\.hearts))
                        Toggle("Zzz", isOn: binding(\.zzz))
                        Toggle("灰尘", isOn: binding(\.dust))
                        Toggle("汗滴", isOn: binding(\.sweat))
                        Toggle("惊叹号", isOn: binding(\.exclaim))
                        Toggle("星光", isOn: binding(\.sparkles))
                    }
                }

                section("阴影") {
                    Toggle("地面阴影", isOn: binding(\.shadowEnabled))
                    if model.draft.shadowEnabled {
                        sliderRow("不透明度", keyPath: \.shadowOpacity, range: 0...1, suffix: "", format: "%.2f")
                    }
                }

                }
                .padding(20)
            }

            Divider()

            HStack {
                Button("恢复角色默认") {
                    model.reset()
                }
                Spacer()
                Button("完成") {
                    model.close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 480, minHeight: 600)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<SettingsDraft, T>) -> Binding<T> {
        Binding(
            get: { model.draft[keyPath: keyPath] },
            set: { newValue in
                model.draft[keyPath: keyPath] = newValue
                model.scheduleApply()
            }
        )
    }

    private func sliderRow(
        _ title: String,
        keyPath: WritableKeyPath<SettingsDraft, Double>,
        range: ClosedRange<Double>,
        suffix: String,
        format: String = "%.0f"
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, model.draft[keyPath: keyPath]) + suffix)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: binding(keyPath), in: range)
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        GroupBox(label: Text(title).font(.headline)) {
            VStack(alignment: .leading, spacing: 10, content: content)
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func scaleLabel(_ value: Int) -> String {
        switch value {
        case 3: return "小（\(value)×）"
        case 4: return "中（\(value)×）"
        case 5: return "大（\(value)×）"
        default: return "\(value)×"
        }
    }
}

final class SettingsWindowController: NSWindowController {
    private let model: SettingsModel

    init(brain: PetBrain) {
        let model = SettingsModel(brain: brain)
        self.model = model

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "MacPet 设置"
        window.minSize = NSSize(width: 480, height: 600)
        window.isReleasedWhenClosed = false

        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let size = window.frame.size
            let x = visible.midX - size.width / 2
            let y = max(visible.minY + 20, visible.maxY - size.height)
            window.setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
        } else {
            window.center()
        }

        super.init(window: window)

        let hosting = NSHostingView(rootView: SettingsView(model: model))
        hosting.autoresizingMask = [.width, .height]
        window.contentView = hosting
        window.orderOut(nil)

        model.onClose = { [weak self] in
            self?.close()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        model.refresh()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func refresh() {
        model.refresh()
    }
}
