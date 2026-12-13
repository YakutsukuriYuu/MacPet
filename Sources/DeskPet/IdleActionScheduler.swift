import Foundation

struct IdleAction: Equatable {
    let animation: String
    let weight: Double
    let cooldown: TimeInterval
    let duration: TimeInterval
    var beforeSleep = false
}

struct IdleActionPlayback: Equatable {
    let animation: String
    let startedAt: TimeInterval
    let duration: TimeInterval

    var endsAt: TimeInterval { startedAt + duration }
}

/// Selects one-shot animations without changing the pet's interaction or sleep clocks.
struct IdleActionScheduler {
    private(set) var playback: IdleActionPlayback?
    private(set) var nextActionAt: TimeInterval = 0
    private var cooldowns: [String: TimeInterval] = [:]
    private var lastAnimation: String?

    mutating func reset(at now: TimeInterval, interval: ClosedRange<Double>) {
        cooldowns.removeAll()
        lastAnimation = nil
        cancel(at: now, interval: interval)
    }

    mutating func cancel(
        at now: TimeInterval,
        interval: ClosedRange<Double>,
        delayUnit: Double = Double.random(in: 0..<1)
    ) {
        playback = nil
        nextActionAt = now + delay(in: interval, unit: delayUnit)
    }

    @discardableResult
    mutating func start(_ action: IdleAction, at now: TimeInterval) -> IdleActionPlayback {
        let value = IdleActionPlayback(
            animation: action.animation,
            startedAt: now,
            duration: action.duration
        )
        playback = value
        lastAnimation = action.animation
        cooldowns[action.animation] = value.endsAt + action.cooldown
        return value
    }

    mutating func update(
        at now: TimeInterval,
        actions: [IdleAction],
        interval: ClosedRange<Double>,
        canStart: Bool,
        sleepAt: TimeInterval? = nil,
        selectionUnit: Double = Double.random(in: 0..<1),
        delayUnit: Double = Double.random(in: 0..<1)
    ) -> IdleActionPlayback? {
        if let active = playback {
            if now < active.endsAt { return active }
            cancel(at: now, interval: interval, delayUnit: delayUnit)
            return nil
        }
        guard canStart else { return nil }
        let remaining = (sleepAt ?? .infinity) - now
        let bedtime = actions.first { $0.beforeSleep && $0.duration.isFinite && $0.duration > 0 }
        let reserved = bedtime?.duration ?? 0
        if let bedtime, remaining > 0, remaining <= reserved,
           now >= cooldowns[bedtime.animation, default: 0] {
            return start(bedtime, at: now)
        }
        guard now >= nextActionAt else { return nil }

        var candidates = actions.filter {
            $0.weight.isFinite && $0.weight > 0
                && $0.duration.isFinite && $0.duration > 0
                && (sleepAt == nil || !$0.beforeSleep)
                && $0.duration + reserved <= remaining
                && now >= cooldowns[$0.animation, default: 0]
        }
        if candidates.count > 1, let lastAnimation {
            candidates.removeAll { $0.animation == lastAnimation }
        }
        guard let maxWeight = candidates.map(\.weight).max(), maxWeight > 0 else {
            nextActionAt = now + 1
            return nil
        }

        // Normalise first so large, valid weights cannot overflow the total.
        let total = candidates.reduce(0) { $0 + $1.weight / maxWeight }
        var ticket = min(max(selectionUnit, 0), 1.0.nextDown) * total
        for action in candidates {
            ticket -= action.weight / maxWeight
            if ticket < 0 { return start(action, at: now) }
        }
        return candidates.last.map { start($0, at: now) }
    }

    private func delay(in interval: ClosedRange<Double>, unit: Double) -> Double {
        interval.lowerBound + (interval.upperBound - interval.lowerBound) * min(max(unit, 0), 1)
    }
}
