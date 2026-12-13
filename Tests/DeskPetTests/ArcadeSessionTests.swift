import AppKit
import XCTest
@testable import DeskPet

final class ArcadeSessionTests: XCTestCase {
    private func wallet() throws -> EconomyStore {
        let name = "MacPet.ArcadeTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return EconomyStore(defaults: defaults)
    }

    func testAbandonedRoundDoesNotSetHighScoreOrAwardCoins() throws {
        let store = try wallet()
        let result = GameResult.settle(gameID: CatchSnacksController.gameID, petID: UUID().uuidString,
                                       score: 120, completed: false, token: UUID(), economy: store)
        XCTAssertEqual(result.best, 0)
        XCTAssertFalse(result.newBest)
        XCTAssertEqual(store.coins, 0)
        XCTAssertTrue(store.state.rewardIDs.isEmpty)
    }

    func testPausedGameIgnoresElapsedTimeAndReleasesHeldInput() throws {
        let pack = try PetPackLoader.load(at: PetPackFixture.make(in: self))
        let session = ArcadeSession(title: .fishing, pack: pack, economy: try wallet())
        let game = try XCTUnwrap(session.game as? TideFishing)
        session.play()
        session.advance(1.7)
        session.input(.action)
        session.advance(0.2)
        session.pause()
        let tension = game.tension
        session.input(.action)
        session.advance(100)
        XCTAssertEqual(game.tension, tension)
        session.play()
        session.advance(0.1)
        XCTAssertLessThan(game.tension, tension)
        session.reset()
        XCTAssertEqual(session.phase, .ready)
        XCTAssertEqual(session.coins, 0)
    }

    func testCompletionSettlesExactlyOnceAndReplayUsesFreshRound() throws {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: "gameHighScores")
        defer { defaults.set(previous, forKey: "gameHighScores") }
        let pack = try PetPackLoader.load(at: PetPackFixture.make(in: self))
        let store = try wallet()
        let session = ArcadeSession(title: .stars, pack: pack, economy: store)
        for round in 1...2 {
            session.play()
            let game = try XCTUnwrap(session.game as? StarTrail)
            for _ in 0..<5 {
                for _ in 0..<game.board.budget where !game.board.solved {
                    let index = try XCTUnwrap(game.board.hint)
                    session.input(.press(game.board.center(index)))
                }
                session.advance(2)
            }
            XCTAssertEqual(session.phase, .result)
            XCTAssertEqual(session.coins, 20)
            session.advance(5)
            XCTAssertEqual(store.coins, 20 * round)
            XCTAssertEqual(store.state.rewardIDs.count, round)
        }
    }

    func testArcadeScenesHaveBackgroundsAndStartAtZero() throws {
        for title in ArcadeTitle.allCases {
            let background = try XCTUnwrap(title.background())
            XCTAssertEqual(background.size, CGSize(width: 720, height: 360))
            let game = title.makeGame()
            game.step(0.1)
            XCTAssertFalse(game.finished)
            XCTAssertEqual(game.score, 0)
        }
    }
}
