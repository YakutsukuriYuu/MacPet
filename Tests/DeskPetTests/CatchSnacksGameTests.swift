import XCTest
@testable import DeskPet

final class CatchSnacksGameTests: XCTestCase {
    func testDefaultsStartThreeSecondCountdownWithFortySecondsOfPlay() {
        let game = CatchSnacksGame(
            width: 400, height: 500, catchY: 80, catchHalfWidth: 20, startedAt: 100
        )
        XCTAssertEqual(game.phase, .countdown)
        XCTAssertEqual(game.countdownNumber, 3)
        XCTAssertEqual(game.remainingSeconds, 40)
        XCTAssertTrue(game.items.isEmpty)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.combo, 0)
        XCTAssertEqual(game.bestCombo, 0)
    }

    func testCountdownBoundariesAndTransitionDoNotSpendPlayingTime() {
        var game = makeGame(startedAt: 100, countdown: 3)
        for (now, number) in [(100.0, 3), (100.999, 3), (101.0, 2), (102.0, 1), (102.999, 1)] {
            XCTAssertTrue(game.update(at: now, playerX: 200).isEmpty)
            XCTAssertEqual(game.countdownNumber, number)
            XCTAssertEqual(game.remainingSeconds, 40)
            XCTAssertTrue(game.items.isEmpty)
        }
        XCTAssertTrue(game.update(at: 103, playerX: 200).isEmpty)
        XCTAssertEqual(game.phase, .playing)
        XCTAssertNil(game.countdownNumber)
        XCTAssertEqual(game.remainingSeconds, 40)
        XCTAssertEqual(game.items.count, 1)
    }

    func testBirthUsesAvailableHeightAndFallsTowardBottomLeftOrigin() throws {
        var game = makeGame()
        game.update(at: 0, playerX: 200)
        let born = try XCTUnwrap(game.items.first)
        XCTAssertEqual(born.y, 480)
        XCTAssertEqual(born.x, 200)
        XCTAssertEqual(born.kind, .snack)
        XCTAssertEqual(born.speed, 160, accuracy: 1e-9)
        game.update(at: 0.5, playerX: 200)
        XCTAssertEqual(try XCTUnwrap(game.items.first).y, 400, accuracy: 1e-9)
    }

    func testLateFirstFrameUsesOriginalCountdownDeadline() throws {
        var game = makeGame(startedAt: 100, countdown: 3)
        game.update(at: 105, playerX: 200)
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.remainingSeconds, 38)
        XCTAssertEqual(try XCTUnwrap(game.items.first).y, 160, accuracy: 1e-8)
    }

    func testLargeDeltaSweepsAcrossCatchLineAndAwardsExactlyOnce() throws {
        var game = makeGame()
        game.update(at: 0, playerX: 200)
        let id = try XCTUnwrap(game.items.first).id
        let catches = game.update(at: 3, playerX: 200)
        XCTAssertEqual(catches.count, 1)
        let caught = try XCTUnwrap(catches.first)
        XCTAssertEqual(caught.item.id, id)
        XCTAssertEqual(caught.item.y, 80)
        XCTAssertEqual(caught.points, 10)
        XCTAssertEqual(caught.combo, 1)
        XCTAssertFalse(game.items.contains { $0.id == id })
        XCTAssertTrue(game.update(at: 3, playerX: 200).isEmpty)
        XCTAssertTrue(game.update(at: 3.1, playerX: 200).isEmpty)
        XCTAssertEqual(game.score, 10)
    }

    func testCatchOccursAtCrossingAndNotBefore() {
        var game = makeGame()
        XCTAssertTrue(game.update(at: 2.499, playerX: 200).isEmpty)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.update(at: 2.5, playerX: 200).count, 1)
        XCTAssertEqual(game.score, 10)
    }

    func testHorizontalCollisionIncludesBothRadiusBoundaries() {
        for playerX in [166.0, 234.0] {
            var game = makeGame()
            XCTAssertEqual(game.update(at: 2.6, playerX: playerX).count, 1, "playerX = \(playerX)")
            XCTAssertEqual(game.score, 10)
        }
    }

    func testHorizontalCollisionRejectsJustOutsideBothBoundaries() {
        for playerX in [165.999, 234.001] {
            var game = makeGame()
            XCTAssertTrue(game.update(at: 2.6, playerX: playerX).isEmpty)
            XCTAssertEqual(game.score, 0)
            XCTAssertEqual(game.combo, 0)
            XCTAssertFalse(game.items.contains { $0.id == 0 })
        }
    }

    func testComboMultiplierChangesOnFifthAndTenthCatchAndCapsAtThree() {
        var game = makeGame()
        var now = 0.0
        let catches = collect(15, game: &game, now: &now)
        XCTAssertEqual(catches.map(\.points), [10, 10, 10, 10, 20, 20, 20, 20, 20, 30, 30, 30, 30, 30, 30])
        XCTAssertEqual(catches.map(\.combo), Array(1...15))
        XCTAssertEqual(game.score, 320)
        XCTAssertEqual(game.combo, 15)
        XCTAssertEqual(game.bestCombo, 15)
    }

    func testMissResetsOnlyCurrentComboAndNextHitStartsAtOne() {
        var game = makeGame()
        var now = 0.0
        XCTAssertEqual(collect(5, game: &game, now: &now).count, 5)
        let score = game.score
        for _ in 0..<20 {
            now += 0.05
            XCTAssertTrue(game.update(at: now, playerX: -1000).isEmpty)
        }
        XCTAssertEqual(game.combo, 0)
        XCTAssertEqual(game.bestCombo, 5)
        XCTAssertEqual(game.score, score)
        let catches = collect(1, game: &game, now: &now)
        XCTAssertEqual(catches.first?.combo, 1)
        XCTAssertEqual(catches.first?.points, 10)
        XCTAssertEqual(game.bestCombo, 5)
    }

    func testBonusAwardsThirtyPointsAndUsesSameComboMultiplier() {
        var calls = 0
        var game = makeGame(randomUnit: {
            defer { calls += 1 }
            return calls.isMultiple(of: 2) ? 0.5 : 0
        })
        var now = 0.0
        let catches = collect(10, game: &game, now: &now)
        XCTAssertEqual(catches.count, 10)
        XCTAssertTrue(catches.allSatisfy { $0.item.kind == .bonus })
        XCTAssertEqual(catches.map(\.points), [30, 30, 30, 30, 60, 60, 60, 60, 60, 90])
        XCTAssertEqual(game.score, 510)
    }

    func testControlledProviderProducesTwelvePercentBonuses() throws {
        var bonuses = 0
        for sample in 0..<100 {
            var calls = 0
            var game = makeGame(randomUnit: {
                defer { calls += 1 }
                return calls.isMultiple(of: 2) ? 0.5 : Double(sample) / 100
            })
            game.update(at: 0, playerX: 200)
            if try XCTUnwrap(game.items.first).kind == .bonus { bonuses += 1 }
            XCTAssertEqual(calls, 2)
        }
        XCTAssertEqual(bonuses, 12)
    }

    func testBonusProbabilityThresholdIsExclusive() throws {
        for (sample, kind) in [(0.119999, CatchSnacksGame.Kind.bonus), (0.12, .snack)] {
            var calls = 0
            var game = makeGame(randomUnit: {
                defer { calls += 1 }
                return calls.isMultiple(of: 2) ? 0.5 : sample
            })
            game.update(at: 0, playerX: 200)
            XCTAssertEqual(try XCTUnwrap(game.items.first).kind, kind)
        }
    }

    func testRandomProviderIsConsumedOnlyWhenAnItemIsBorn() {
        var calls = 0
        var game = makeGame(countdown: 3, randomUnit: { calls += 1; return 0.5 })
        XCTAssertEqual(calls, 0)
        game.update(at: 2.9, playerX: 200)
        XCTAssertEqual(calls, 0)
        game.update(at: 3, playerX: 200)
        XCTAssertEqual(calls, 2)
        game.update(at: 3, playerX: 200)
        game.update(at: 3.5, playerX: 200)
        XCTAssertEqual(calls, 2)
        game.update(at: 3.75, playerX: 200)
        XCTAssertEqual(calls, 4)
    }

    func testProviderControlsHorizontalPositionAndClampsEndpoints() throws {
        for (sample, expectedX) in [(-1.0, 20.0), (0, 20), (0.5, 200), (1, 380), (2, 380)] {
            var calls = 0
            var game = makeGame(randomUnit: {
                defer { calls += 1 }
                return calls.isMultiple(of: 2) ? sample : 0.5
            })
            game.update(at: 0, playerX: 200)
            XCTAssertEqual(try XCTUnwrap(game.items.first).x, expectedX)
        }
    }

    func testWallClockExpiryClearsItemsWithoutAwardingLateCatches() {
        var game = makeGame(startedAt: 100, countdown: 3)
        game.update(at: 103, playerX: 200)
        XCTAssertFalse(game.items.isEmpty)
        XCTAssertTrue(game.update(at: 143, playerX: 200).isEmpty)
        XCTAssertEqual(game.phase, .finished)
        XCTAssertEqual(game.remainingSeconds, 0)
        XCTAssertNil(game.countdownNumber)
        XCTAssertTrue(game.items.isEmpty)
        XCTAssertEqual(game.score, 0)
        XCTAssertTrue(game.update(at: 1000, playerX: 200).isEmpty)
        XCTAssertEqual(game.score, 0)
    }

    func testDelayedFrameCannotExtendGameByClampingDelta() {
        var game = makeGame(startedAt: 100, countdown: 3)
        game.update(at: 103, playerX: -1000)
        game.update(at: 142.999, playerX: -1000)
        XCTAssertEqual(game.phase, .playing)
        XCTAssertEqual(game.remainingSeconds, 0.001, accuracy: 1e-9)
        game.update(at: 200, playerX: 200)
        XCTAssertEqual(game.phase, .finished)
        XCTAssertEqual(game.remainingSeconds, 0)
        XCTAssertTrue(game.items.isEmpty)
    }

    func testFinishedGameCannotRewindOrGainMorePoints() {
        var game = makeGame()
        game.update(at: 3, playerX: 200)
        XCTAssertEqual(game.score, 10)
        game.update(at: 40, playerX: 200)
        for now in [3.0, 39.0, 41.0] {
            XCTAssertTrue(game.update(at: now, playerX: 200).isEmpty)
            XCTAssertEqual(game.phase, .finished)
            XCTAssertEqual(game.score, 10)
            XCTAssertTrue(game.items.isEmpty)
        }
        game.cancel()
        XCTAssertEqual(game.phase, .finished)
    }

    func testCancellationDuringCountdownIsTerminal() {
        var game = makeGame(countdown: 3)
        game.cancel()
        game.cancel()
        XCTAssertEqual(game.phase, .cancelled)
        XCTAssertNil(game.countdownNumber)
        XCTAssertEqual(game.remainingSeconds, 0)
        XCTAssertTrue(game.update(at: 4, playerX: 200).isEmpty)
        XCTAssertTrue(game.items.isEmpty)
        XCTAssertEqual(game.score, 0)
    }

    func testCancelClearsItemsPreservesResultAndNewGameStartsClean() {
        var game = makeGame()
        game.update(at: 3, playerX: 200)
        XCTAssertEqual(game.score, 10)
        XCTAssertFalse(game.items.isEmpty)
        game.cancel()
        XCTAssertEqual(game.phase, .cancelled)
        XCTAssertTrue(game.items.isEmpty)
        XCTAssertTrue(game.update(at: 4, playerX: 200).isEmpty)
        XCTAssertEqual(game.score, 10)
        game = makeGame(startedAt: 10, countdown: 3)
        XCTAssertEqual(game.phase, .countdown)
        XCTAssertEqual(game.countdownNumber, 3)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.combo, 0)
        XCTAssertEqual(game.bestCombo, 0)
        XCTAssertTrue(game.items.isEmpty)
        XCTAssertEqual(game.update(at: 15.6, playerX: 200).count, 1)
        XCTAssertEqual(game.score, 10)
    }

    func testDuplicateAndBackwardTimestampsCannotRewindOrDuplicateItems() {
        var game = makeGame()
        game.update(at: 1, playerX: 200)
        let items = game.items
        let remaining = game.remainingSeconds
        for now in [1.0, 0.5, -10.0] {
            XCTAssertTrue(game.update(at: now, playerX: 200).isEmpty)
            XCTAssertEqual(game.items, items)
            XCTAssertEqual(game.remainingSeconds, remaining)
        }
    }

    func testSparseAndFrequentUpdatesAgreeOnCatchOrderAndScore() {
        var sparse = makeGame()
        var frequent = makeGame()
        let sparseCatches = sparse.update(at: 20, playerX: 200)
        var frequentCatches: [CatchSnacksGame.Catch] = []
        for tick in 0...400 {
            frequentCatches += frequent.update(at: Double(tick) * 0.05, playerX: 200)
        }
        XCTAssertEqual(sparseCatches.map(\.item.id), frequentCatches.map(\.item.id))
        XCTAssertEqual(sparseCatches.map(\.points), frequentCatches.map(\.points))
        XCTAssertEqual(sparseCatches.map(\.combo), frequentCatches.map(\.combo))
        XCTAssertEqual(sparse.score, frequent.score)
        XCTAssertEqual(sparse.combo, frequent.combo)
        XCTAssertEqual(sparse.items.map(\.id), frequent.items.map(\.id))
        for (left, right) in zip(sparse.items, frequent.items) {
            XCTAssertEqual(left.y, right.y, accuracy: 1e-8)
        }
    }

    func testSpawnCadenceAndFlightTimeRampWhileItemsStayBounded() throws {
        var game = makeGame()
        var seen: Set<Int> = []
        var births: [(time: Double, flightTime: Double)] = []
        for tick in 0...3900 {
            let now = Double(tick) / 100
            game.update(at: now, playerX: -1000)
            XCTAssertLessThanOrEqual(game.items.count, 12)
            for item in game.items where seen.insert(item.id).inserted {
                XCTAssertTrue((20...380).contains(item.x))
                births.append((now, 400 / item.speed))
            }
        }
        XCTAssertGreaterThan(births.count, 50)
        XCTAssertEqual(births[1].time - births[0].time, 0.75, accuracy: 0.02)
        let last = try XCTUnwrap(births.last)
        let lateInterval = last.time - births[births.count - 2].time
        XCTAssertGreaterThanOrEqual(lateInterval, 0.44)
        XCTAssertLessThan(lateInterval, 0.50)
        XCTAssertEqual(births[0].flightTime, 2.5, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(last.flightTime, 1.8)
        XCTAssertLessThan(last.flightTime, 1.9)
        XCTAssertEqual(game.score, 0)
    }

    func testZeroDurationFinishesAtCountdownBoundaryWithoutSpawning() {
        var game = makeGame(duration: 0, countdown: 3)
        game.update(at: 2.999, playerX: 200)
        XCTAssertEqual(game.phase, .countdown)
        XCTAssertEqual(game.remainingSeconds, 0)
        game.update(at: 3, playerX: 200)
        XCTAssertEqual(game.phase, .finished)
        XCTAssertTrue(game.items.isEmpty)
    }

    private func makeGame(
        startedAt: TimeInterval = 0,
        duration: TimeInterval = 40,
        countdown: TimeInterval = 0,
        randomUnit: @escaping () -> Double = { 0.5 }
    ) -> CatchSnacksGame {
        CatchSnacksGame(
            width: 400, height: 500, catchY: 80, catchHalfWidth: 20,
            startedAt: startedAt, duration: duration, countdown: countdown,
            randomUnit: randomUnit
        )
    }

    private func collect(
        _ count: Int,
        game: inout CatchSnacksGame,
        now: inout TimeInterval
    ) -> [CatchSnacksGame.Catch] {
        var catches: [CatchSnacksGame.Catch] = []
        while catches.count < count && now < 39 {
            now += 0.05
            catches += game.update(at: now, playerX: 200)
        }
        return catches
    }
}
