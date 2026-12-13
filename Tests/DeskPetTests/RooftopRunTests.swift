import XCTest
@testable import DeskPet

final class RooftopRunTests: XCTestCase {
    func testIdleEarnsNothingAndGameOverFreezes() {
        let game = RooftopRun()
        game.step(45)
        XCTAssertTrue(game.finished)
        XCTAssertEqual(game.lives, 0)
        XCTAssertEqual(game.score, 0)
        XCTAssertLessThan(game.elapsed, 6)
        let end = game.elapsed
        game.input(.action)
        game.step(1)
        XCTAssertEqual(game.elapsed, end)
        XCTAssertEqual(game.jumps, 0)
    }

    func testJumpBudgetResetsOnlyOnLanding() {
        let game = RooftopRun()
        game.input(.press(.zero))
        game.input(.move(.zero))
        game.input(.release)
        game.step(0.28)
        XCTAssertEqual(game.jumps, 1)
        XCTAssertGreaterThan(game.altitude, 75)
        game.input(.action)
        game.step(0.33)
        XCTAssertGreaterThan(game.altitude, 155)
        game.input(.action)
        game.step(0.12)
        XCTAssertLessThan(game.altitude, 160)
        game.step(0.43)
        XCTAssertEqual(game.altitude, 0)
        XCTAssertEqual(game.jumps, 0)
    }

    func testTwinCollisionCostsOneLifeAndBreaksCombo() {
        let game = RooftopRun()
        for wave in game.waves {
            if wave.pattern == .twins {
                XCTAssertGreaterThan(game.combo, 3)
                game.step(wave.time + 0.4 - game.elapsed)
                XCTAssertEqual(game.lives, 2)
                XCTAssertEqual(game.combo, 0)
                return
            }
            jump(game, wave, shift: 0)
            game.step(wave.time + 0.4 - game.elapsed)
        }
        XCTFail("路线缺少双障碍")
    }

    func testPerfectRouteWithTimingTolerance() {
        for shift in [-0.08, 0, 0.08] {
            let game = RooftopRun()
            for wave in game.waves { jump(game, wave, shift: shift) }
            game.step(2)
            XCTAssertEqual(game.elapsed, 45)
            XCTAssertTrue(game.finished)
            XCTAssertEqual(game.lives, 3)
            XCTAssertEqual(game.combo, 28)
            XCTAssertEqual(game.score, 220)
        }
    }

    func testFrameQuantizedInputsAcrossRefreshRates() {
        for fps in [24, 30, 60, 120] {
            let game = RooftopRun()
            var actions = [Double]()
            for wave in game.waves {
                if wave.pattern == .tower || wave.pattern == .twins {
                    actions += [wave.time - 0.54, wave.time - 0.26]
                } else {
                    actions.append(wave.time - 0.335)
                }
            }
            for _ in 0...45 * fps {
                if let next = actions.first, game.elapsed >= next {
                    game.input(.action)
                    actions.removeFirst()
                }
                game.step(1 / Double(fps))
            }
            XCTAssertTrue(game.finished)
            XCTAssertEqual(game.lives, 3)
            XCTAssertEqual(game.score, 220)
        }
    }

    private func jump(_ game: RooftopRun, _ wave: RooftopRun.Wave, shift: Double) {
        let high = wave.pattern == .tower || wave.pattern == .twins
        let start = wave.time - (high ? 0.54 : 0.335) + shift
        game.step(start - game.elapsed)
        XCTAssertEqual(game.jumps, 0)
        game.input(.action)
        if high {
            game.step(0.28)
            game.input(.action)
        }
    }
}
