import XCTest
@testable import DeskPet

final class TideFishingTests: XCTestCase {
    func testNoPassiveOrHeldRewards() {
        for held in [false, true] {
            let game = TideFishing()
            if held { game.input(.action) }
            for _ in 0..<550 {
                game.step(0.1)
                if held { game.input(.action) }
            }
            XCTAssertTrue(game.finished)
            XCTAssertEqual(game.score, 0)
        }
    }

    func testEarlyPressRequiresReleaseAndFreshHook() {
        let game = TideFishing()
        game.input(.press(.zero))
        game.step(1.8)
        game.input(.action)
        XCTAssertEqual(game.phase, .bite)
        game.input(.release)
        game.input(.press(.zero))
        XCTAssertEqual(game.phase, .reeling)
        game.step(1.7)
        XCTAssertEqual(game.phase, .landed)
        XCTAssertEqual(game.score, 15)
        game.input(.release)
        game.input(.action)
        game.step(0.3)
        XCTAssertEqual(game.score, 15)
    }

    func testMissAndSlack() {
        let game = TideFishing()
        game.step(3.5)
        XCTAssertEqual(game.phase, .missed)
        waitForBite(game)
        game.input(.action)
        game.input(.release)
        game.step(1.3)
        XCTAssertEqual(game.phase, .escaped)
        XCTAssertEqual(game.score, 0)
    }

    func testSecondFishBreaksLineWithoutRelease() {
        let game = TideFishing()
        waitForBite(game)
        game.input(.action)
        game.step(1.8)
        game.input(.release)
        waitForBite(game)
        game.input(.action)
        for _ in 0..<30 where game.phase == .reeling { game.step(0.1) }
        XCTAssertEqual(game.phase, .snapped)
        XCTAssertEqual(game.score, 15)
    }

    func testFollowCuesForFullRound() {
        let game = TideFishing()
        var held = false
        var rareBonus = false
        for _ in 0..<275 {
            let press = game.phase == .bite || (game.phase == .reeling && !game.easeOff)
            if held != press { game.input(press ? .action : .release) }
            held = press
            let previous = game.score
            game.step(0.2)
            if game.score - previous == 32 { rareBonus = true }
            XCTAssertLessThanOrEqual(game.status.count, 14)
            XCTAssertTrue((0...1).contains(game.progress))
            XCTAssertTrue((0...1).contains(game.tension))
        }
        game.step(0.001)
        XCTAssertTrue(game.finished)
        XCTAssertTrue(rareBonus)
        XCTAssertGreaterThanOrEqual(game.catches, 6)
        XCTAssertTrue((100...220).contains(game.score))
        let final = game.score
        game.input(.action)
        game.step(60)
        XCTAssertEqual(game.score, final)
    }

    private func waitForBite(_ game: TideFishing) {
        for _ in 0..<60 where game.phase != .bite { game.step(0.1) }
        XCTAssertEqual(game.phase, .bite)
    }
}
