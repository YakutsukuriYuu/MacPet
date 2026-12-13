import XCTest
@testable import DeskPet

final class PetRoutineTests: XCTestCase {
    private let yawn = IdleAction(animation: "yawn", weight: 1, cooldown: 40, duration: 3, beforeSleep: true)
    private let groom = IdleAction(animation: "groom", weight: 1, cooldown: 0, duration: 4)

    func testReservesTimeForYawnAndFinishesItAtBedtime() {
        var scheduler = IdleActionScheduler()
        let actions = [yawn, groom]
        XCTAssertNil(scheduler.update(at: 84, actions: actions, interval: 8...8, canStart: true, sleepAt: 90))
        XCTAssertNil(scheduler.update(at: 87, actions: actions, interval: 8...8, canStart: false, sleepAt: 90))
        let playback = scheduler.update(at: 87, actions: actions, interval: 8...8, canStart: true, sleepAt: 90)
        XCTAssertEqual(playback?.animation, "yawn")
        XCTAssertEqual(playback?.endsAt, 90)
        XCTAssertNil(scheduler.update(at: 90, actions: actions, interval: 8...8, canStart: true, sleepAt: 90))
    }

    func testSleepCueBypassesIntervalButRespectsCooldownAfterInterruption() {
        var scheduler = IdleActionScheduler()
        scheduler.reset(at: 80, interval: 16...16)
        XCTAssertNotNil(scheduler.update(at: 87, actions: [yawn], interval: 16...16, canStart: true, sleepAt: 90))
        scheduler.cancel(at: 88, interval: 16...16)
        XCTAssertNil(scheduler.update(at: 110, actions: [yawn], interval: 16...16, canStart: true, sleepAt: 113))
    }

    func testSleepCueReturnsToRandomPoolWhenAutoSleepIsOff() {
        var scheduler = IdleActionScheduler()
        XCTAssertNil(scheduler.update(at: 10, actions: [yawn], interval: 8...8, canStart: true, sleepAt: 90))
        XCTAssertEqual(scheduler.update(at: 12, actions: [yawn], interval: 8...8, canStart: true)?.animation, "yawn")
    }

    func testWalkAvoidsWallsAndSkipsCrampedAreas() {
        XCTAssertNil(PetBrain.walkHeading(left: 0, right: -1, distance: 70, preferRight: true))
        XCTAssertNil(PetBrain.walkHeading(left: 8, right: 5, distance: 70, preferRight: true))
        XCTAssertEqual(PetBrain.walkHeading(left: 0, right: 45, distance: 70, preferRight: false), .right)
        XCTAssertEqual(PetBrain.walkHeading(left: 90, right: 10, distance: 70, preferRight: true), .left)
        XCTAssertEqual(PetBrain.walkHeading(left: 90, right: 110, distance: 70, preferRight: false), .left)
    }
}
