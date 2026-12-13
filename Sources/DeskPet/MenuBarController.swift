import AppKit
import Sparkle

final class MenuBarController: NSObject, NSMenuDelegate {
    private let brain: PetBrain
    private let statusItem: NSStatusItem
    private let statusMenu = NSMenu()
    private var updates: SPUStandardUpdaterController?

    var pets: [PetSummary] = []
    var onSelectPet: ((String) -> Void)?
    var onReloadPets: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onOpenArcade: ((ArcadeTitle) -> Void)?
    var onStartCatchSnacks: (() -> Void)?
    var onEndGame: (() -> Void)?
    var onOpenShop: (() -> Void)?
    var coinBalance: (() -> Int)?
    var onSelectActivityArea: (() -> Void)?
    var onShowActivityArea: (() -> Void)?
    var onResetActivityArea: (() -> Void)?

    init(brain: PetBrain) {
        self.brain = brain
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            if let image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "MacPet") {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "🐱"
            }
            button.toolTip = "MacPet"
        }

        // Command-line previews and tests have no installed bundle to replace.
        if Bundle.main.bundleURL.pathExtension == "app", snapshotPath == nil,
           Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            updates = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
        statusMenu.delegate = self
        statusItem.menu = statusMenu
        rebuildStatusMenu()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildStatusMenu()
    }

    // MARK: - Menus

    private func rebuildStatusMenu() {
        statusMenu.removeAllItems()
        statusMenu.addItem(item(
            title: brain.isHidden ? "显示桌宠" : "隐藏桌宠",
            action: #selector(toggleVisibility)
        ))
        statusMenu.addItem(item(
            title: brain.isSleeping ? "叫醒" : "哄睡",
            action: #selector(toggleSleep)
        ))
        statusMenu.addItem(item(title: "逗它一下", action: #selector(playWithPet)))
        statusMenu.addItem(gameMenuItem())
        statusMenu.addItem(shopMenuItem())
        statusMenu.addItem(areaMenuItem())
        statusMenu.addItem(petMenuItem())
        statusMenu.addItem(sizeMenuItem())
        statusMenu.addItem(item(title: "回到屏幕中央", action: #selector(recenter)))
        statusMenu.addItem(item(title: "设置…", action: #selector(openSettings), key: ","))
        if let updates {
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let check = NSMenuItem(title: "检查更新…（当前 \(version)）", action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
            check.target = updates
            statusMenu.addItem(check)
            let automatic = item(title: "自动检查并安装更新", action: #selector(toggleUpdates))
            automatic.state = updates.updater.automaticallyChecksForUpdates && updates.updater.automaticallyDownloadsUpdates ? .on : .off
            statusMenu.addItem(automatic)
        }
        statusMenu.addItem(.separator())
        statusMenu.addItem(item(title: "退出桌宠", action: #selector(quit), key: "q"))
    }

    func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item(
            title: brain.isSleeping ? "叫醒" : "哄睡",
            action: #selector(toggleSleep)
        ))
        menu.addItem(item(title: "逗它一下", action: #selector(playWithPet)))
        menu.addItem(gameMenuItem())
        menu.addItem(shopMenuItem())
        menu.addItem(areaMenuItem())
        menu.addItem(petMenuItem())
        menu.addItem(sizeMenuItem())
        menu.addItem(.separator())
        menu.addItem(item(title: "隐藏桌宠", action: #selector(toggleVisibility)))
        menu.addItem(item(title: "设置…", action: #selector(openSettings)))
        menu.addItem(item(title: "退出桌宠", action: #selector(quit)))
        return menu
    }

    private func shopMenuItem() -> NSMenuItem {
        item(title: "商店…（\(coinBalance?() ?? 0) 金币）", action: #selector(openShop))
    }

    private func areaMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "活动范围", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        let bounds = brain.activityBounds
        let description = Prefs.activityArea == nil ? "当前屏幕全范围" : "已设置：\(Int(bounds.width)) × \(Int(bounds.height))"
        let status = NSMenuItem(title: description, action: nil, keyEquivalent: "")
        status.isEnabled = false
        submenu.addItem(status)
        submenu.addItem(.separator())
        let select = item(title: "框选范围…", action: #selector(selectActivityArea))
        select.isEnabled = !brain.isGameControlled
        submenu.addItem(select)
        let show = item(title: "显示范围", action: #selector(showActivityArea))
        show.isEnabled = Prefs.activityArea != nil
        submenu.addItem(show)
        let reset = item(title: "恢复全屏", action: #selector(resetActivityArea))
        reset.isEnabled = Prefs.activityArea != nil && !brain.isGameControlled
        submenu.addItem(reset)
        root.submenu = submenu
        return root
    }

    private func gameMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "游戏", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for title in ArcadeTitle.allCases {
            let entry = item(title: title.name, action: #selector(openArcade(_:)))
            entry.representedObject = title.rawValue
            entry.image = NSImage(systemSymbolName: title.symbol, accessibilityDescription: nil)
            entry.isEnabled = !brain.isGameControlled && onOpenArcade != nil
            submenu.addItem(entry)
        }
        submenu.addItem(.separator())
        let start = item(title: "接零食", action: #selector(startCatchSnacks))
        start.isEnabled = !brain.isGameControlled && onStartCatchSnacks != nil
        start.state = brain.isGameControlled ? .on : .off
        submenu.addItem(start)
        if brain.isGameControlled {
            submenu.addItem(.separator())
            submenu.addItem(item(title: "结束本局", action: #selector(endGame)))
        }
        root.submenu = submenu
        return root
    }

    private func petMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "宠物", action: nil, keyEquivalent: "")
        let submenu = NSMenu()

        if pets.isEmpty {
            let empty = NSMenuItem(title: "（没有找到角色包）", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
        } else {
            let nameCounts = Dictionary(grouping: pets, by: { $0.name }).mapValues { $0.count }
            for pet in pets {
                let title = (nameCounts[pet.name] ?? 0) > 1
                    ? "\(pet.name) (\(pet.id))"
                    : pet.name
                let entry = item(title: title, action: #selector(selectPet(_:)))
                entry.representedObject = pet.id
                entry.state = pet.id == brain.petID ? .on : .off
                submenu.addItem(entry)
            }
        }

        submenu.addItem(.separator())
        submenu.addItem(item(title: "打开宠物文件夹", action: #selector(openPetsFolder)))
        submenu.addItem(item(title: "重新加载角色列表", action: #selector(reloadPets)))

        root.submenu = submenu
        return root
    }

    private func sizeMenuItem() -> NSMenuItem {
        let root = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for value in brain.scalePresets {
            let entry = item(title: scaleTitle(value), action: #selector(changeScale(_:)))
            entry.representedObject = value
            entry.state = brain.scale == value ? .on : .off
            submenu.addItem(entry)
        }
        root.submenu = submenu
        return root
    }

    private func scaleTitle(_ value: Int) -> String {
        switch value {
        case 3: return "小"
        case 4: return "中"
        case 5: return "大"
        default: return "\(value)×"
        }
    }

    private func item(title: String, action: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    // MARK: - Actions

    @objc private func toggleUpdates() {
        guard let updater = updates?.updater else { return }
        let enabled = !(updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates)
        updater.automaticallyChecksForUpdates = enabled
        updater.automaticallyDownloadsUpdates = enabled
    }

    @objc private func openShop() { onOpenShop?() }

    @objc private func selectActivityArea() { onSelectActivityArea?() }

    @objc private func showActivityArea() { onShowActivityArea?() }

    @objc private func resetActivityArea() { onResetActivityArea?() }

    @objc private func openArcade(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let title = ArcadeTitle(rawValue: value) else { return }
        onOpenArcade?(title)
    }

    @objc private func startCatchSnacks() {
        onStartCatchSnacks?()
    }

    @objc private func endGame() {
        onEndGame?()
    }

    @objc private func toggleVisibility() {
        brain.toggleVisibility()
    }

    @objc private func toggleSleep() {
        brain.toggleSleep()
    }

    @objc private func playWithPet() {
        brain.playWithPet()
    }

    @objc private func changeScale(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? Int else { return }
        brain.changeScale(value)
    }

    @objc private func recenter() {
        brain.recenter()
    }

    @objc private func selectPet(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        onSelectPet?(id)
    }

    @objc private func openPetsFolder() {
        PetLibrary.ensureUserFolder()
        NSWorkspace.shared.open(PetLibrary.userPetsURL)
    }

    @objc private func reloadPets() {
        onReloadPets?()
    }

    @objc private func openSettings() {
        onOpenSettings?()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

// Opening settings or changing the desktop mid-round used to silently discard rewards.
extension MenuBarController: NSMenuItemValidation {
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard brain.isGameControlled else { return true }
        return menuItem.action == #selector(endGame) || menuItem.action == #selector(quit)
    }
}
