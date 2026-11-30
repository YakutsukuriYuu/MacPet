import XCTest
@testable import DeskPet

final class IdleActionSchedulerTests: XCTestCase {
    private let wave = IdleAction(animation: "wave", weight: 1, cooldown: 0, duration: 4)

    func testDoesNotStartBeforeScheduledInterval() {
        var scheduler = IdleActionScheduler()
        scheduler.reset(at: 100, interval: 8...8)

        XCTAssertEqual(scheduler.nextActionAt, 108)
        for now in [100.0, 107.999] {
            XCTAssertNil(scheduler.update(
                at: now, actions: [wave], interval: 8...8, canStart: true,
                selectionUnit: 0, delayUnit: 0
            ))
            XCTAssertNil(scheduler.playback)
        }
        XCTAssertEqual(scheduler.update(
            at: 108, actions: [wave], interval: 8...8, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ), IdleActionPlayback(animation: "wave", startedAt: 108, duration: 4))
    }

    func testDoesNotStartWhenStartingIsDisallowed() {
        var scheduler = IdleActionScheduler()
        scheduler.reset(at: 10, interval: 2...2)

        for now in [12.0, 100.0] {
            XCTAssertNil(scheduler.update(
                at: now, actions: [wave], interval: 2...2, canStart: false,
                selectionUnit: 0, delayUnit: 0
            ))
            XCTAssertNil(scheduler.playback)
        }
        XCTAssertEqual(scheduler.nextActionAt, 12)
        XCTAssertEqual(scheduler.update(
            at: 100, actions: [wave], interval: 2...2, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.startedAt, 100)
    }

    func testCompletesOneFullCycleAndSchedulesNextInterval() throws {
        var scheduler = IdleActionScheduler()
        let playback = try XCTUnwrap(scheduler.update(
            at: 100, actions: [wave], interval: 5...9, canStart: true,
            selectionUnit: 0, delayUnit: 0.25
        ))
        XCTAssertEqual(playback.endsAt, 104)
        for now in [100.5, 103.999] {
            XCTAssertEqual(scheduler.update(
                at: now, actions: [wave], interval: 5...9, canStart: true,
                selectionUnit: 0, delayUnit: 0.25
            ), playback)
        }

        XCTAssertNil(scheduler.update(
            at: 104, actions: [wave], interval: 5...9, canStart: true,
            selectionUnit: 0, delayUnit: 0.25
        ))
        XCTAssertNil(scheduler.playback)
        XCTAssertEqual(scheduler.nextActionAt, 110)
        XCTAssertNil(scheduler.update(
            at: 109.999, actions: [wave], interval: 5...9, canStart: true,
            selectionUnit: 0, delayUnit: 0.25
        ))
        XCTAssertEqual(scheduler.update(
            at: 110, actions: [wave], interval: 5...9, canStart: true,
            selectionUnit: 0, delayUnit: 0.25
        )?.startedAt, 110)
    }

    func testDisallowingNewStartsDoesNotInterruptActivePlayback() {
        var scheduler = IdleActionScheduler()
        let playback = scheduler.start(wave, at: 10)

        XCTAssertEqual(scheduler.update(
            at: 13, actions: [wave], interval: 3...3, canStart: false,
            selectionUnit: 0, delayUnit: 0
        ), playback)
        XCTAssertNil(scheduler.update(
            at: 14, actions: [wave], interval: 3...3, canStart: false,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertNil(scheduler.playback)
        XCTAssertEqual(scheduler.nextActionAt, 17)
    }

    func testCancelDiscardsPlaybackAndReschedulesFromCancellationTime() throws {
        var scheduler = IdleActionScheduler()
        let cancelled = scheduler.start(wave, at: 100)
        scheduler.cancel(at: 101, interval: 8...16, delayUnit: 0.25)

        XCTAssertNil(scheduler.playback)
        XCTAssertEqual(scheduler.nextActionAt, 111)
        for now in [101.0, 104.0, 110.999] {
            XCTAssertNil(scheduler.update(
                at: now, actions: [wave], interval: 8...16, canStart: true,
                selectionUnit: 0, delayUnit: 0.25
            ))
            XCTAssertNil(scheduler.playback)
        }
        let restarted = try XCTUnwrap(scheduler.update(
            at: 111, actions: [wave], interval: 8...16, canStart: true,
            selectionUnit: 0, delayUnit: 0.25
        ))
        XCTAssertEqual(restarted.startedAt, 111)
        XCTAssertEqual(restarted.duration, wave.duration)
        XCTAssertNotEqual(restarted, cancelled)
    }

    func testCooldownStartsAtPlaybackEndRatherThanStart() {
        var scheduler = IdleActionScheduler()
        let action = IdleAction(animation: "wave", weight: 1, cooldown: 10, duration: 4)
        scheduler.start(action, at: 100)

        XCTAssertNil(scheduler.update(
            at: 104, actions: [action], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        for now in [110.0, 113.0] {
            XCTAssertNil(scheduler.update(
                at: now, actions: [action], interval: 1...1, canStart: true,
                selectionUnit: 0, delayUnit: 0
            ))
        }
        XCTAssertEqual(scheduler.update(
            at: 114, actions: [action], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.startedAt, 114)
    }

    func testLateCompletionUpdateDoesNotExtendActionCooldown() {
        var scheduler = IdleActionScheduler()
        let action = IdleAction(animation: "wave", weight: 1, cooldown: 10, duration: 4)
        scheduler.start(action, at: 100)

        // The action ended at 104 even though the next update arrives at 110.
        XCTAssertNil(scheduler.update(
            at: 110, actions: [action], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertNil(scheduler.update(
            at: 113, actions: [action], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertEqual(scheduler.update(
            at: 114, actions: [action], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.startedAt, 114)
    }

    func testTwoEligibleCandidatesDoNotRepeatConsecutively() {
        var scheduler = IdleActionScheduler()
        let actions = [
            IdleAction(animation: "wave", weight: 100, cooldown: 0, duration: 1),
            IdleAction(animation: "stretch", weight: 1, cooldown: 0, duration: 1),
        ]

        for (now, expected) in [(0.0, "wave"), (2.0, "stretch"), (4.0, "wave"), (6.0, "stretch")] {
            XCTAssertEqual(scheduler.update(
                at: now, actions: actions, interval: 1...1, canStart: true,
                selectionUnit: 0, delayUnit: 0
            )?.animation, expected)
            XCTAssertNil(scheduler.update(
                at: now + 1, actions: actions, interval: 1...1, canStart: true,
                selectionUnit: 0, delayUnit: 0
            ))
        }
    }

    func testPreviousActionCanRepeatWhenAlternativeIsCoolingDown() {
        var scheduler = IdleActionScheduler()
        let first = IdleAction(animation: "wave", weight: 1, cooldown: 0, duration: 1)
        let second = IdleAction(animation: "stretch", weight: 1, cooldown: 100, duration: 1)
        scheduler.start(second, at: 0)
        XCTAssertNil(scheduler.update(
            at: 1, actions: [first, second], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertEqual(scheduler.update(
            at: 2, actions: [first, second], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.animation, "wave")
        XCTAssertNil(scheduler.update(
            at: 3, actions: [first, second], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertEqual(scheduler.update(
            at: 4, actions: [first, second], interval: 1...1, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.animation, "wave")
    }

    func testSelectionUnitChoosesWeightedBucketsAndClampsEndpoints() {
        let actions = [
            IdleAction(animation: "first", weight: 1, cooldown: 0, duration: 1),
            IdleAction(animation: "second", weight: 2, cooldown: 0, duration: 1),
            IdleAction(animation: "third", weight: 1, cooldown: 0, duration: 1),
        ]
        let samples: [(Double, String)] = [
            (-1, "first"), (0, "first"), (0.249999, "first"),
            (0.25, "second"), (0.749999, "second"),
            (0.75, "third"), (1, "third"), (2, "third"),
        ]
        for (unit, expected) in samples {
            var scheduler = IdleActionScheduler()
            XCTAssertEqual(scheduler.update(
                at: 100, actions: actions, interval: 8...16, canStart: true,
                selectionUnit: unit, delayUnit: 0
            )?.animation, expected, "selectionUnit = \(unit)")
        }
    }

    func testHugeFiniteWeightsDoNotOverflowWeightedSelection() {
        let maximum = Double.greatestFiniteMagnitude
        let actions = [
            IdleAction(animation: "first", weight: maximum, cooldown: 0, duration: 1),
            IdleAction(animation: "second", weight: maximum / 2, cooldown: 0, duration: 1),
        ]
        for (unit, expected) in [(0.0, "first"), (0.5, "first"), (0.75, "second"), (1.0, "second")] {
            var scheduler = IdleActionScheduler()
            XCTAssertEqual(scheduler.update(
                at: 100, actions: actions, interval: 8...16, canStart: true,
                selectionUnit: unit, delayUnit: 0
            )?.animation, expected, "selectionUnit = \(unit)")
        }
    }

    func testInvalidWeightsAndDurationsAreNeverSelected() {
        var actions = [IdleAction]()
        for (index, value) in [0.0, -1.0, Double.nan, Double.infinity].enumerated() {
            actions.append(IdleAction(animation: "bad-weight-\(index)", weight: value, cooldown: 0, duration: 1))
            actions.append(IdleAction(animation: "bad-duration-\(index)", weight: 1, cooldown: 0, duration: value))
        }
        actions.append(wave)
        for unit in [0.0, 0.5, 1.0] {
            var scheduler = IdleActionScheduler()
            XCTAssertEqual(scheduler.update(
                at: 100, actions: actions, interval: 8...16, canStart: true,
                selectionUnit: unit, delayUnit: 0
            )?.animation, "wave")
        }
    }

    func testResetClearsPlaybackCooldownAndPreviousSelection() {
        var scheduler = IdleActionScheduler()
        let first = IdleAction(animation: "wave", weight: 1, cooldown: 1000, duration: 1)
        let second = IdleAction(animation: "stretch", weight: 1, cooldown: 0, duration: 1)
        scheduler.start(first, at: 0)
        scheduler.reset(at: 10, interval: 2...2)

        XCTAssertNil(scheduler.playback)
        XCTAssertEqual(scheduler.nextActionAt, 12)
        XCTAssertEqual(scheduler.update(
            at: 12, actions: [first, second], interval: 2...2, canStart: true,
            selectionUnit: 0, delayUnit: 0
        )?.animation, "wave")
    }
}
