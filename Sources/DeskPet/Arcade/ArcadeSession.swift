import SwiftUI

/// One round owns one settlement token. Hidden and suspended rounds have no timer.
final class ArcadeSession: ObservableObject {
    enum Phase { case ready, running, paused, result }
    let title: ArcadeTitle
    let pet: ArcadePet
    let petID: String
    let background: NSImage?
    private let economy: EconomyStore
    private(set) var game: ArcadeGame
    private(set) var phase = Phase.ready
    private(set) var coins = 0
    private(set) var best: Int
    private(set) var newBest = false
    private var token = UUID()
    private var timer: Timer?
    private var lastTime = 0.0

    init(title: ArcadeTitle, pack: PetPack, economy: EconomyStore) {
        self.title = title
        self.economy = economy
        pet = ArcadePet(pack: pack)
        petID = pack.id
        background = title.background()
        game = title.makeGame()
        best = Prefs.highScore(for: title.rawValue, petID: pack.id)
    }

    deinit { timer?.invalidate() }

    func play() {
        guard phase != .running else { return }
        if phase == .result { reset() }
        phase = .running
        objectWillChange.send()
        lastTime = ProcessInfo.processInfo.systemUptime
        let frequency = title == .rooftop ? 60.0 : 30.0
        let timer = Timer(timeInterval: 1.0 / frequency, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            let elapsed = now - self.lastTime
            self.lastTime = now
            if elapsed > 0.5 { self.pause() } else { self.advance(elapsed) }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func pause() {
        guard phase == .running else { return }
        game.input(.release)
        timer?.invalidate()
        timer = nil
        phase = .paused
        objectWillChange.send()
    }

    func reset() {
        pause()
        token = UUID()
        coins = 0
        newBest = false
        game = title.makeGame()
        phase = .ready
        objectWillChange.send()
    }

    func input(_ event: ArcadeInput) {
        guard phase == .running else { return }
        game.input(event)
    }

    func advance(_ dt: Double) {
        guard phase == .running, dt > 0 else { return }
        game.step(dt)
        if game.finished {
            phase = .result
            timer?.invalidate()
            timer = nil
            let result = GameResult.settle(gameID: title.rawValue, petID: petID, score: game.score,
                                           completed: true, token: token, economy: economy)
            coins = result.coins
            newBest = result.newBest
            best = result.best
        }
        objectWillChange.send()
    }
}
