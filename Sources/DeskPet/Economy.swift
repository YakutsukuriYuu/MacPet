import Foundation

enum FoodProduct: String, CaseIterable, Identifiable {
    case snack, meal

    var id: String { rawValue }
    var name: String { self == .snack ? "小零食" : "丰盛正餐" }
    var price: Int { self == .snack ? 5 : 15 }
    var detail: String {
        self == .snack ? "一份小小的心意，让宠物开心一下。" : "好好吃一顿，给陪伴多一点温暖。"
    }
    var symbol: String { self == .snack ? "carrot.fill" : "fork.knife" }
}

/// Shared across characters. Mutations return the actual transaction result.
struct Economy: Codable, Equatable {
    private(set) var coins = 0
    private(set) var inventory: [String: Int] = [:]
    private(set) var rewardIDs: [UUID] = []
    static let rewardHistoryLimit = 128

    init() {
        inventory = Dictionary(uniqueKeysWithValues: FoodProduct.allCases.map { ($0.rawValue, 0) })
    }

    private enum CodingKeys: String, CodingKey { case coins, inventory, rewardIDs }

    init(from decoder: Decoder) throws {
        self = try Decoded(from: decoder).state
    }

    // Keep recovery information outside the persisted and equatable wallet.
    struct Decoded: Decodable {
        var state = Economy()
        var needsBackup = false

        private struct Entry<Value: Decodable>: Decodable {
            let value: Value?
            init(from decoder: Decoder) throws {
                value = try? decoder.singleValueContainer().decode(Value.self)
            }
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            var damaged = false
            func read<T: Decodable>(_ key: CodingKeys, fallback: T) -> T {
                guard values.contains(key) else { return fallback }
                do { return try values.decode(T.self, forKey: key) }
                catch {
                    damaged = true
                    return fallback
                }
            }

            let coins = read(.coins, fallback: 0)
            let counts = read(.inventory, fallback: [String: Entry<Int>]())
            let ids = read(.rewardIDs, fallback: [Entry<UUID>]())
            state.coins = max(0, coins)
            for product in FoodProduct.allCases {
                guard let entry = counts[product.rawValue] else { continue }
                let count = entry.value ?? 0
                if entry.value == nil || count < 0 { damaged = true }
                state.inventory[product.rawValue] = max(0, count)
            }
            // Keep the most recent occurrence, including after discarding invalid IDs.
            let valid = ids.compactMap(\.value)
            var seen = Set<UUID>()
            state.rewardIDs = Array(valid.reversed().filter { seen.insert($0).inserted }
                .prefix(Economy.rewardHistoryLimit).reversed())
            needsBackup = damaged || coins < 0 || valid.count != ids.count
        }
    }

    func count(_ product: FoodProduct) -> Int { inventory[product.rawValue] ?? 0 }

    @discardableResult
    mutating func purchase(_ product: FoodProduct) -> Bool {
        guard coins >= product.price, count(product) < Int.max else { return false }
        coins -= product.price
        inventory[product.rawValue] = count(product) + 1
        return true
    }

    @discardableResult
    mutating func consume(_ product: FoodProduct) -> Bool {
        guard count(product) > 0 else { return false }
        inventory[product.rawValue] = count(product) - 1
        return true
    }

    @discardableResult
    mutating func awardGameScore(_ score: Int, sessionID: UUID, completed: Bool) -> Int {
        guard !rewardIDs.contains(sessionID) else { return 0 }
        rewardIDs.append(sessionID)
        if rewardIDs.count > Self.rewardHistoryLimit {
            rewardIDs.removeFirst(rewardIDs.count - Self.rewardHistoryLimit)
        }
        guard completed, score >= 10 else { return 0 }
        let reward = min(score / 10, Int.max - coins)
        coins += reward
        return reward
    }
}
