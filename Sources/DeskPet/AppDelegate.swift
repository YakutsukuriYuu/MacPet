import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var library: PetLibrary?
    private var brain: PetBrain?
    private var menuBar: MenuBarController?
    private var settingsWindow: SettingsWindowController?
    private var arcade: ArcadeController?
    private var catchSnacks: CatchSnacksController?
    private var economy: EconomyStore?
    private var shopWindow: ShopWindowController?
    private let areaSelector = ActivityAreaSelector()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        PetLibrary.ensureUserFolder()

        let library = PetLibrary(petsDir: petsDirPath.map { URL(fileURLWithPath: $0) })
        let packs = library.reload()
        self.library = library

        let preferredID = petIDOverride ?? Prefs.selectedPetID
        let preferredPack = preferredID.flatMap { library.pack(id: $0) }
        guard let initial = preferredPack ?? library.pack(id: "orange-cat") ?? packs.first else {
            presentNoPetsAlert()
            NSApp.terminate(nil)
            return
        }

        let brain = PetBrain(pack: initial)
        let menuBar = MenuBarController(brain: brain)
        let settingsWindow = SettingsWindowController(brain: brain)
        let economy = EconomyStore()
        let shopWindow = ShopWindowController(brain: brain, economy: economy)
        let arcade = ArcadeController(economy: economy)
        self.arcade = arcade
        let catchSnacks = CatchSnacksController(brain: brain, economy: economy)
        brain.contextMenuProvider = { [weak menuBar] in menuBar?.makeContextMenu() }

        self.brain = brain
        self.menuBar = menuBar
        self.settingsWindow = settingsWindow
        self.catchSnacks = catchSnacks
        self.economy = economy
        self.shopWindow = shopWindow
        Prefs.selectedPetID = initial.id

        menuBar.pets = library.summaries
        menuBar.onSelectPet = { [weak self] id in self?.switchPet(id: id) }
        menuBar.onReloadPets = { [weak self] in self?.reloadPets() }
        menuBar.onOpenSettings = { [weak self] in
            guard self?.brain?.isGameControlled == false else { return }
            self?.catchSnacks?.cancel()
            self?.settingsWindow?.show()
        }
        menuBar.onOpenArcade = { [weak self] title in
            guard let self, let brain = self.brain, !brain.isGameControlled,
                  let pack = self.library?.pack(id: brain.petID) else { return }
            self.areaSelector.cancel()
            self.catchSnacks?.cancel()
            self.arcade?.show(title, pack: pack)
        }
        menuBar.onStartCatchSnacks = { [weak self] in
            self?.arcade?.suspend()
            self?.settingsWindow?.close()
            self?.areaSelector.cancel()
            self?.shopWindow?.close()
            self?.catchSnacks?.start()
        }
        menuBar.onEndGame = { [weak catchSnacks] in catchSnacks?.endRound() }
        menuBar.coinBalance = { [weak economy] in economy?.coins ?? 0 }
        menuBar.onOpenShop = { [weak self] in
            guard self?.brain?.isGameControlled == false else { return }
            self?.catchSnacks?.cancel()
            self?.areaSelector.cancel()
            self?.shopWindow?.show()
        }
        menuBar.onSelectActivityArea = { [weak self] in self?.selectActivityArea() }
        menuBar.onShowActivityArea = { [weak self] in
            guard let self, Prefs.activityArea != nil, let brain = self.brain else { return }
            self.areaSelector.show(rect: brain.activityBounds)
        }
        menuBar.onResetActivityArea = { [weak self] in
            self?.areaSelector.cancel()
            self?.catchSnacks?.cancel()
            self?.brain?.setActivityArea(nil)
        }

        brain.start()

        if let id = argument(after: "--arcade"), let title = ArcadeTitle(rawValue: id) {
            menuBar.onOpenArcade?(title)
        }
        if shopMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { shopWindow.show() }
        }
        if areaSelectionMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.selectActivityArea() }
        }

        if catchSnacksMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                catchSnacks.start()
            }
        }

        if settingsMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                settingsWindow.show()
            }
        }

        if settingsTestMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                brain.setOverrides(PetOverrides(
                    behavior: BehaviorOverrides(
                        walkSpeed: 88,
                        autoSleep: true,
                        sleepAfter: 42,
                        jumpVelocity: 620
                    ),
                    effects: EffectsOverrides(
                        hearts: false,
                        zzz: true,
                        dust: true,
                        sweat: true,
                        exclaim: true,
                        sparkles: true
                    ),
                    speech: SpeechOverrides(
                        enabled: true,
                        intervalMin: 12,
                        intervalMax: 25,
                        duration: 5
                    ),
                    shadow: ShadowOverrides(enabled: true, opacity: 0.9)
                ))
                settingsWindow.show()
            }
        }

        if let path = snapshotPath {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                brain.snapshot(to: path)
                NSApp.terminate(nil)
            }
        }

        if demoActionsMode {
            var delay: TimeInterval = 1
            for action in initial.idleActions {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    brain.previewIdleAction(named: action.animation)
                }
                delay += action.duration + 1.2
            }
        }

        if demoMode {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                brain.playWithPet()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                brain.toggleSleep()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.5) {
                brain.toggleSleep()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7.0) {
                brain.demoJump()
            }
            if let other = library.packs.first(where: { $0.id != initial.id }) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 9.0) {
                    self.switchPet(id: other.id)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        areaSelector.cancel()
        arcade?.clear()
        catchSnacks?.cancel()
        brain?.saveState()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func selectActivityArea() {
        guard let brain else { return }
        catchSnacks?.cancel()
        shopWindow?.close()
        settingsWindow?.close()
        let size = brain.window.frame.size
        areaSelector.start(minimumSize: CGSize(width: size.width + 16, height: size.height + 48)) { [weak self] area in
            guard let self, let brain = self.brain else { return }
            brain.setActivityArea(area)
            self.areaSelector.show(rect: brain.activityBounds)
        }
    }

    private func switchPet(id: String) {
        guard let pack = library?.pack(id: id), let brain else { return }
        if brain.petID != id, arcade?.prepareForPackChange() == false { return }
        brain.switchPack(to: pack)
        Prefs.selectedPetID = id
        settingsWindow?.refresh()
        shopWindow?.refresh()
    }

    private func reloadPets() {
        guard let library else { return }
        guard arcade?.prepareForPackChange() != false else { return }
        library.reload()
        menuBar?.pets = library.summaries

        if let brain, let pack = library.pack(id: brain.petID) {
            brain.switchPack(to: pack)
            settingsWindow?.refresh()
            shopWindow?.refresh()
        } else if let first = library.packs.first {
            switchPet(id: first.id)
        }
        if !library.issues.isEmpty {
            let alert = NSAlert()
            alert.messageText = "已载入 \(library.packs.count) 个角色，\(library.issues.count) 项需要检查"
            alert.informativeText = library.issues.prefix(4).joined(separator: "\n")
            alert.addButton(withTitle: "好")
            alert.addButton(withTitle: "打开角色文件夹")
            if alert.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.open(PetLibrary.userPetsURL) }
        }
    }

    private func presentNoPetsAlert() {
        let alert = NSAlert()
        alert.messageText = "没有找到任何桌宠角色包"
        alert.informativeText = """
        请把角色包（包含 pet.json 的文件夹）放到：
        \(PetLibrary.userPetsURL.path)

        也可以在启动时指定目录：
        DeskPet --pets-dir <目录>
        """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "打开宠物文件夹")
        alert.addButton(withTitle: "退出")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(PetLibrary.userPetsURL)
        }
    }
}
