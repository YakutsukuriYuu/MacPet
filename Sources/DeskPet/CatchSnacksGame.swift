import Foundation

struct CatchSnacksGame {
    enum Phase: Equatable {
        case countdown, playing, finished, cancelled
    }

    enum Kind: Equatable {
        case snack, bonus
    }

    struct Item: Identifiable, Equatable {
        let id: Int
        var x: Double
        var y: Double
        let kind: Kind
        let speed: Double
    }

    struct Catch: Equatable {
        let item: Item
        let points: Int
        let combo: Int
    }

    private(set) var phase: Phase
    private(set) var items: [Item] = []
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var bestCombo = 0

    private let width: Double
    private let spawnY: Double
    private let catchY: Double
    private let catchHalfWidth: Double
    private let startedAt: TimeInterval
    private let duration: TimeInterval
    private let countdown: TimeInterval
    private let randomUnit: () -> Double
    private var elapsed: TimeInterval = 0
    private var simulatedTime: TimeInterval = 0
    private var nextSpawnAt: TimeInterval = 0
    private var nextID = 0
    private let maximumItems = 12

    init(
        width: Double,
        height: Double,
        catchY: Double,
        catchHalfWidth: Double,
        startedAt: TimeInterval,
        duration: TimeInterval = 40,
        countdown: TimeInterval = 3,
        randomUnit: @escaping () -> Double = { Double.random(in: 0..<1) }
    ) {
        self.width = max(0, width)
        self.spawnY = height - 20
        self.catchY = catchY
        self.catchHalfWidth = max(0, catchHalfWidth)
        self.startedAt = startedAt
        self.duration = duration.isFinite ? max(0, duration) : 40
        self.countdown = countdown.isFinite ? max(0, countdown) : 3
        self.randomUnit = randomUnit
        phase = self.countdown > 0 ? .countdown : (self.duration > 0 ? .playing : .finished)
    }

    var remainingSeconds: Double {
        guard phase != .finished, phase != .cancelled else { return 0 }
        return max(0, duration - max(0, elapsed - countdown))
    }

    var countdownNumber: Int? {
        guard phase == .countdown else { return nil }
        return Int(ceil(max(0, countdown - elapsed)))
    }

    /// `now` uses the same monotonic clock as `startedAt`; stale updates cannot rewind play.
    @discardableResult
    mutating func update(at now: TimeInterval, playerX: Double) -> [Catch] {
        guard phase == .countdown || phase == .playing, now.isFinite else { return [] }
        elapsed = max(elapsed, max(0, now - startedAt))
        guard elapsed < countdown + duration else {
            phase = .finished
            items.removeAll()
            return []
        }
        guard elapsed >= countdown else { return [] }
        phase = .playing
        let targetTime = elapsed - countdown
        var catches: [Catch] = []

        // Advance to each birth before creating it, so a late frame never gives old
        // snacks a new lifetime or skips a catch-line crossing.
        while nextSpawnAt <= targetTime {
            catches += advance(by: nextSpawnAt - simulatedTime, playerX: playerX)
            simulatedTime = nextSpawnAt
            if items.count < maximumItems {
                let progress = min(1, nextSpawnAt / max(duration, .leastNonzeroMagnitude))
                let margin = min(20, width / 2)
                let x = margin + (width - 2 * margin) * unit()
                let kind: Kind = unit() < 0.12 ? .bonus : .snack
                let flightTime = 2.5 - 0.7 * progress
                items.append(Item(
                    id: nextID, x: x, y: spawnY, kind: kind,
                    speed: max(1, spawnY - catchY) / flightTime
                ))
                nextID += 1
            }
            let progress = min(1, nextSpawnAt / max(duration, .leastNonzeroMagnitude))
            nextSpawnAt += 0.75 - 0.30 * progress
        }
        catches += advance(by: targetTime - simulatedTime, playerX: playerX)
        simulatedTime = targetTime
        return catches
    }

    mutating func cancel() {
        guard phase == .countdown || phase == .playing else { return }
        phase = .cancelled
        items.removeAll()
    }

    private mutating func unit() -> Double {
        let value = randomUnit()
        return value.isFinite ? min(max(value, 0), 1) : 0.5
    }

    private mutating func advance(by delta: TimeInterval, playerX: Double) -> [Catch] {
        guard delta > 0 else { return [] }
        var survivors: [Item] = []
        var crossings: [(time: TimeInterval, item: Item)] = []
        for var item in items {
            let crossingTime = max(0, (item.y - catchY) / item.speed)
            if crossingTime <= delta + 1e-10 {
                item.y = catchY
                crossings.append((crossingTime, item))
            } else {
                item.y -= item.speed * delta
                survivors.append(item)
            }
        }
        items = survivors
        crossings.sort {
            $0.time == $1.time ? $0.item.id < $1.item.id : $0.time < $1.time
        }
        var catches: [Catch] = []
        for crossing in crossings {
            let item = crossing.item
            if abs(item.x - playerX) <= catchHalfWidth + 14 {
                combo += 1
                bestCombo = max(bestCombo, combo)
                let points = (item.kind == .bonus ? 30 : 10) * min(3, 1 + combo / 5)
                score += points
                catches.append(Catch(item: item, points: points, combo: combo))
            } else {
                combo = 0
            }
        }
        return catches
    }
}
