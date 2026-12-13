import Combine
import Foundation

/// Use one store for every character, with transactions on the main thread.
final class EconomyStore: ObservableObject {
    static let storageKey = "DeskPet.economy.v1"
    static let backupKey = storageKey + ".backup"
    @Published private(set) var state: Economy
    private let defaults: UserDefaults

    var coins: Int { state.coins }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let raw = defaults.object(forKey: Self.storageKey) else {
            state = Economy()
            return
        }
        let decoded = (raw as? Data).flatMap { try? JSONDecoder().decode(Economy.Decoded.self, from: $0) }
        if decoded?.needsBackup != false {
            // Keep the latest damaged value intact, even after the next transaction.
            defaults.set(raw, forKey: Self.backupKey)
        }
        state = decoded?.state ?? Economy()
    }

    func count(_ product: FoodProduct) -> Int { state.count(product) }

    @discardableResult
    func purchase(_ product: FoodProduct) -> Bool {
        var next = state
        guard next.purchase(product) else { return false }
        return commit(next)
    }

    @discardableResult
    func consume(_ product: FoodProduct) -> Bool {
        var next = state
        guard next.consume(product) else { return false }
        return commit(next)
    }

    @discardableResult
    func awardGameScore(_ score: Int, sessionID: UUID, completed: Bool) -> Int {
        var next = state
        let reward = next.awardGameScore(score, sessionID: sessionID, completed: completed)
        guard next != state else { return 0 }
        return commit(next) ? reward : 0
    }

    private func commit(_ next: Economy) -> Bool {
        guard let data = try? JSONEncoder().encode(next) else { return false }
        // One replacement contains the balance, inventory and settlement history.
        // Persist before publishing so observers can immediately reload the same state.
        defaults.set(data, forKey: Self.storageKey)
        state = next
        return true
    }
}
