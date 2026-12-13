import Combine
import XCTest
@testable import DeskPet

final class EconomyTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "DeskPetTests.Economy.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testProductsHaveStableIdentityAndPrices() {
        XCTAssertEqual(FoodProduct.allCases, [.snack, .meal])
        XCTAssertEqual(FoodProduct.snack.price, 5)
        XCTAssertEqual(FoodProduct.meal.price, 15)
        for product in FoodProduct.allCases {
            XCTAssertEqual(product.id, product.rawValue)
            XCTAssertFalse(product.name.isEmpty)
            XCTAssertFalse(product.detail.isEmpty)
            XCTAssertFalse(product.symbol.isEmpty)
        }
    }

    func testNewWalletHasNoStarterCoinsOrStock() {
        let store = EconomyStore(defaults: defaults)
        XCTAssertEqual(store.coins, 0)
        FoodProduct.allCases.forEach { XCTAssertEqual(store.count($0), 0) }
    }

    func testPurchaseUpdatesBalanceAndStockTogetherAndPersistsImmediately() {
        let store = fundedStore(score: 200)
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertEqual(store.coins, 15)
        XCTAssertEqual(store.count(.snack), 1)
        XCTAssertTrue(store.purchase(.meal))
        XCTAssertEqual(store.coins, 0)
        let reloaded = EconomyStore(defaults: defaults)
        XCTAssertEqual(reloaded.state, store.state)
        XCTAssertEqual(reloaded.count(.meal), 1)
        XCTAssertEqual(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("DeskPet.economy") }.count, 1)
    }

    func testInsufficientBalanceChangesNeitherMemoryNorSave() {
        let store = fundedStore(score: 40)
        let before = store.state
        let data = defaults.data(forKey: EconomyStore.storageKey)
        XCTAssertFalse(store.purchase(.snack))
        XCTAssertEqual(store.state, before)
        XCTAssertEqual(defaults.data(forKey: EconomyStore.storageKey), data)
    }

    func testConsumeDecrementsOnlySelectedStockAndPersists() {
        let store = fundedStore(score: 250)
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertTrue(store.purchase(.meal))
        XCTAssertTrue(store.consume(.snack))
        XCTAssertEqual(store.coins, 0)
        XCTAssertEqual(store.count(.snack), 1)
        XCTAssertEqual(store.count(.meal), 1)
        XCTAssertEqual(EconomyStore(defaults: defaults).state, store.state)
    }

    func testEmptyConsumeChangesNothing() {
        let store = EconomyStore(defaults: defaults)
        let before = store.state
        XCTAssertFalse(store.consume(.meal))
        XCTAssertEqual(store.state, before)
        XCTAssertNil(defaults.data(forKey: EconomyStore.storageKey))
    }

    func testRewardFloorsScoreAndRequiresAtLeastTen() {
        var economy = Economy()
        for (score, expected) in [(0, 0), (9, 0), (10, 1), (19, 1), (29, 2)] {
            XCTAssertEqual(economy.awardGameScore(score, sessionID: UUID(), completed: true), expected)
        }
        XCTAssertEqual(economy.coins, 4)
    }

    func testNegativeScoresAndEarlyCancellationAwardZero() {
        let store = EconomyStore(defaults: defaults)
        for score in [Int.min, -10, 0, 9, 100, Int.max] {
            XCTAssertEqual(store.awardGameScore(score, sessionID: UUID(), completed: false), 0)
        }
        XCTAssertEqual(store.awardGameScore(Int.min, sessionID: UUID(), completed: true), 0)
        XCTAssertEqual(store.coins, 0)
    }

    func testRewardDeduplicatesAndPersistsSessionID() {
        let store = EconomyStore(defaults: defaults)
        let id = UUID()
        XCTAssertEqual(store.awardGameScore(99, sessionID: id, completed: true), 9)
        let data = defaults.data(forKey: EconomyStore.storageKey)
        XCTAssertEqual(store.awardGameScore(999, sessionID: id, completed: true), 0)
        XCTAssertEqual(defaults.data(forKey: EconomyStore.storageKey), data)
        let reloaded = EconomyStore(defaults: defaults)
        XCTAssertEqual(reloaded.awardGameScore(999, sessionID: id, completed: true), 0)
        XCTAssertEqual(reloaded.coins, 9)
    }

    func testCancelledSessionCannotLaterBePaid() {
        let store = EconomyStore(defaults: defaults)
        let id = UUID()
        XCTAssertEqual(store.awardGameScore(100, sessionID: id, completed: false), 0)
        let reloaded = EconomyStore(defaults: defaults)
        XCTAssertEqual(reloaded.awardGameScore(100, sessionID: id, completed: true), 0)
        XCTAssertEqual(reloaded.coins, 0)
    }

    func testLowScoreSessionCannotBeResettledWithHigherScore() {
        var economy = Economy()
        let id = UUID()
        XCTAssertEqual(economy.awardGameScore(9, sessionID: id, completed: true), 0)
        XCTAssertEqual(economy.awardGameScore(100, sessionID: id, completed: true), 0)
    }

    func testRewardHistoryKeepsMostRecent128AcrossReload() {
        let store = EconomyStore(defaults: defaults)
        let ids = (0..<140).map { _ in UUID() }
        for id in ids { store.awardGameScore(10, sessionID: id, completed: true) }
        let reloaded = EconomyStore(defaults: defaults)
        XCTAssertEqual(reloaded.state.rewardIDs, Array(ids.suffix(128)))
        XCTAssertEqual(reloaded.coins, 140)
        XCTAssertEqual(reloaded.awardGameScore(10, sessionID: ids[12], completed: true), 0)
    }

    func testMalformedJSONAndWrongStoredTypeStartSafelyEmpty() {
        for badValue: Any in [Data("not json".utf8), Data("[]".utf8), "wrong type", Data("{\"coins\":\"oops\"}".utf8)] {
            defaults.set(badValue, forKey: EconomyStore.storageKey)
            let store = EconomyStore(defaults: defaults)
            XCTAssertEqual(store.coins, 0)
            XCTAssertEqual(store.count(.snack), 0)
            XCTAssertEqual(store.awardGameScore(10, sessionID: UUID(), completed: true), 1)
            XCTAssertEqual(EconomyStore(defaults: defaults).coins, 1)
        }
    }

    func testDamagedEntriesPreserveOtherProductsAndSettledRounds() throws {
        let id = UUID()
        let raw = try JSONSerialization.data(withJSONObject: [
            "coins": 25, "inventory": ["snack": "bad", "meal": 2] as [String: Any],
            "rewardIDs": [false, id.uuidString, "bad", NSNull()] as [Any],
        ] as [String: Any])
        defaults.set(raw, forKey: EconomyStore.storageKey)
        let store = EconomyStore(defaults: defaults)
        XCTAssertEqual(defaults.data(forKey: EconomyStore.storageKey), raw)
        XCTAssertEqual(defaults.data(forKey: EconomyStore.backupKey), raw)
        XCTAssertEqual(store.coins, 25)
        XCTAssertEqual(store.count(.snack), 0)
        XCTAssertEqual(store.count(.meal), 2)
        XCTAssertEqual(store.awardGameScore(100, sessionID: id, completed: true), 0)
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertEqual(EconomyStore(defaults: defaults).state, store.state)
        XCTAssertEqual(defaults.data(forKey: EconomyStore.backupKey), raw)
    }

    func testWrongFieldTypesOnlyResetAffectedFields() throws {
        let raw = Data(#"{"coins":true,"inventory":{"meal":3},"rewardIDs":{}}"#.utf8)
        let wallet = try JSONDecoder().decode(Economy.self, from: raw)
        XCTAssertEqual(wallet.coins, 0)
        XCTAssertEqual(wallet.count(.meal), 3)
        XCTAssertTrue(wallet.rewardIDs.isEmpty)
        defaults.set(Data(#"{"coins":15,"inventory":[]}"#.utf8), forKey: EconomyStore.storageKey)
        XCTAssertEqual(EconomyStore(defaults: defaults).coins, 15)
    }

    func testUnreadableWalletBacksUpOriginalTypeBeforeFirstWrite() {
        for raw: Any in [Data("broken".utf8), "unexpected string"] {
            defaults.set(raw, forKey: EconomyStore.storageKey)
            let store = EconomyStore(defaults: defaults)
            XCTAssertEqual(store.awardGameScore(10, sessionID: UUID(), completed: true), 1)
            XCTAssertTrue((defaults.object(forKey: EconomyStore.backupKey) as? NSObject)?.isEqual(raw) == true)
        }
    }

    func testNegativeSavedValuesClampAndUnknownProductsAreIgnored() throws {
        try seed(coins: -100, inventory: ["snack": -5, "meal": 2, "unknown": Int.max])
        let store = EconomyStore(defaults: defaults)
        XCTAssertEqual(store.coins, 0)
        XCTAssertEqual(store.count(.snack), 0)
        XCTAssertEqual(store.count(.meal), 2)
        XCTAssertNil(store.state.inventory["unknown"])
        XCTAssertFalse(store.purchase(.snack))
        XCTAssertTrue(store.consume(.meal))
    }

    func testMissingFieldsDefaultToZero() {
        defaults.set(Data("{}".utf8), forKey: EconomyStore.storageKey)
        let store = EconomyStore(defaults: defaults)
        XCTAssertEqual(store.coins, 0)
        XCTAssertEqual(store.count(.meal), 0)
        XCTAssertTrue(store.state.rewardIDs.isEmpty)
        XCTAssertNil(defaults.object(forKey: EconomyStore.backupKey))
    }

    func testLoadedHistoryIsBoundedAndDeduplicated() throws {
        let ids = (0..<150).map { _ in UUID() }
        try seed(coins: 0, inventory: [:], ids: ids + [ids[0]])
        let store = EconomyStore(defaults: defaults)
        XCTAssertEqual(store.state.rewardIDs.count, 128)
        XCTAssertEqual(Set(store.state.rewardIDs).count, 128)
        XCTAssertEqual(store.state.rewardIDs.last, ids[0])
    }

    func testRewardSaturatesBalanceAndReturnsActualAmount() throws {
        try seed(coins: Int.max - 2, inventory: [:])
        let store = EconomyStore(defaults: defaults)
        let id = UUID()
        XCTAssertEqual(store.awardGameScore(Int.max, sessionID: id, completed: true), 2)
        XCTAssertEqual(store.coins, Int.max)
        XCTAssertEqual(store.awardGameScore(Int.max, sessionID: UUID(), completed: true), 0)
        XCTAssertEqual(EconomyStore(defaults: defaults).coins, Int.max)
        XCTAssertEqual(store.awardGameScore(Int.max, sessionID: id, completed: true), 0)
    }

    func testInventoryOverflowRejectsPurchaseWithoutCharging() throws {
        try seed(coins: 20, inventory: ["snack": Int.max])
        let store = EconomyStore(defaults: defaults)
        let before = store.state
        XCTAssertFalse(store.purchase(.snack))
        XCTAssertEqual(store.state, before)
        XCTAssertTrue(store.consume(.snack))
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertEqual(store.count(.snack), Int.max)
        XCTAssertEqual(store.coins, 15)
    }

    func testPublishedTransactionsContainConsistentPersistedSnapshots() {
        let store = EconomyStore(defaults: defaults)
        var snapshots: [Economy] = []
        var persisted: [Economy] = []
        let observation = store.$state.dropFirst().sink { value in
            snapshots.append(value)
            persisted.append(EconomyStore(defaults: self.defaults).state)
        }
        store.awardGameScore(50, sessionID: UUID(), completed: true)
        XCTAssertTrue(store.purchase(.snack))
        XCTAssertTrue(store.consume(.snack))
        XCTAssertEqual(snapshots.count, 3)
        XCTAssertEqual(snapshots, persisted)
        XCTAssertEqual(snapshots[1].coins, 0)
        XCTAssertEqual(snapshots[1].count(.snack), 1)
        withExtendedLifetime(observation) {}
    }

    func testShopChecksStockBeforeBrainAndDoesNotConsumeOnBusyRejection() {
        let store = fundedStore(score: 50)
        var calls = 0
        let shop = ShopModel(economy: store, petName: { "角色 A" }, feedFood: { _ in
            calls += 1
            XCTAssertEqual(store.count(.snack), 1)
            return false
        })
        shop.feed(.snack)
        XCTAssertEqual(calls, 0)
        XCTAssertTrue(shop.message.contains("库存"))
        shop.purchase(.snack)
        let before = store.state
        shop.feed(.snack)
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(store.state, before)
        XCTAssertTrue(shop.message.contains("宠物正忙"))
    }

    func testShopSuccessfulFeedbackPrecedesConsumptionAndIsVisibleWithoutSpeech() {
        let store = fundedStore(score: 50)
        store.purchase(.snack)
        let shop = ShopModel(economy: store, petName: { "角色 A" }, feedFood: { product in
            XCTAssertEqual(product, .snack)
            XCTAssertEqual(store.count(product), 1)
            XCTAssertEqual(EconomyStore(defaults: self.defaults).count(product), 1)
            return true
        })
        shop.feed(.snack)
        XCTAssertEqual(store.count(.snack), 0)
        XCTAssertEqual(EconomyStore(defaults: defaults).count(.snack), 0)
        XCTAssertTrue(shop.message.contains("喂食成功"))
        XCTAssertTrue(shop.message.contains("角色 A"))
    }

    func testCharacterRefreshSharesWalletAndInventory() {
        let store = fundedStore(score: 200)
        var name = "角色 A"
        let shop = ShopModel(economy: store, petName: { name }, feedFood: { _ in true })
        shop.purchase(.meal)
        XCTAssertEqual(store.coins, 5)
        name = "角色 B"
        shop.refresh()
        XCTAssertEqual(shop.petName, "角色 B")
        XCTAssertEqual(store.count(.meal), 1)
        XCTAssertEqual(store.coins, 5)
        shop.feed(.meal)
        XCTAssertEqual(store.count(.meal), 0)
        XCTAssertTrue(shop.message.contains("角色 B"))
    }

    func testShopInsufficientFundsHasIndependentMessageAndNoMutation() {
        let store = EconomyStore(defaults: defaults)
        let shop = ShopModel(economy: store, petName: { "角色" }, feedFood: { _ in
            XCTFail("Empty stock must never reach the brain")
            return true
        })
        let before = store.state
        shop.purchase(.meal)
        XCTAssertTrue(shop.message.contains("余额不足"))
        XCTAssertEqual(store.state, before)
        XCTAssertEqual(store.coins, 0)
    }

    private func fundedStore(score: Int) -> EconomyStore {
        let store = EconomyStore(defaults: defaults)
        store.awardGameScore(score, sessionID: UUID(), completed: true)
        return store
    }

    private func seed(coins: Int, inventory: [String: Int], ids: [UUID] = []) throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "coins": coins,
            "inventory": inventory,
            "rewardIDs": ids.map(\.uuidString),
        ])
        defaults.set(data, forKey: EconomyStore.storageKey)
    }
}
