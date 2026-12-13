import XCTest
@testable import DeskPet

final class StarTrailTests: XCTestCase {
    func testTutorialTracesOnlyMatchingPortsAndLocksAfterCompletion() {
        let game = StarTrail()
        XCTAssertEqual(game.board.powered, [5])
        XCTAssertEqual(game.board.hint, 6)
        game.input(.press(game.board.center(6)))
        XCTAssertEqual(game.board.powered, [5, 6, 7])
        XCTAssertTrue(game.board.lit.isEmpty)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.board.hint, 2)
        game.input(.press(game.board.center(2)))
        XCTAssertEqual(game.board.lit, [4])
        XCTAssertEqual(game.score, 40)
        game.input(.press(game.board.center(2)))
        XCTAssertEqual(game.board.moves, 2)
        XCTAssertEqual(game.score, 40)
        game.step(2)
        XCTAssertEqual(game.level, 1)
        XCTAssertEqual(game.board.moves, 0)
    }

    func testWaitingHintsAndBackgroundClicksDoNotPlay() {
        let game = StarTrail()
        let original = game.board.tiles
        for event in [ArcadeInput.move(game.board.center(6)), .release, .action,
                      .press(.zero), .press(game.board.center(0)), .press(CGPoint(x: 540, y: 180))] {
            game.input(event)
            game.step(3600)
        }
        XCTAssertEqual(game.board.tiles, original)
        XCTAssertEqual(game.board.moves, 0)
        XCTAssertEqual(game.score, 0)
        XCTAssertEqual(game.level, 0)
        XCTAssertFalse(game.finished)
    }

    func testExtraRotationsReduceEfficiency() {
        let game = StarTrail()
        for tile in [5, 5, 6, 2] { game.input(.press(game.board.center(tile))) }
        XCTAssertTrue(game.board.solved)
        XCTAssertEqual(game.score, 36)
    }

    func testHintClicksCompleteFiveLevelsAndStop() throws {
        let game = StarTrail()
        for level in 0..<5 {
            XCTAssertEqual(game.level, level)
            XCTAssertFalse(game.finished)
            XCTAssertFalse(game.board.solved)
            for _ in 0..<game.board.budget {
                game.input(.action)
                XCTAssertLessThanOrEqual(game.status.count, 14)
                let tile = try XCTUnwrap(game.board.hint)
                game.input(.press(game.board.center(tile)))
                game.input(.release)
                game.step(0.2)
                if game.board.solved { break }
            }
            XCTAssertEqual(game.board.lit, Set(game.board.lamps))
            XCTAssertEqual(game.score, 40 * (level + 1))
            game.step(2)
        }
        XCTAssertTrue(game.finished)
        game.input(.press(game.board.center(game.board.source)))
        game.step(10)
        XCTAssertEqual(game.score, 200)
    }

    func testGeneratedLayoutsHaveSolvableBranchesAndValidHitTargets() throws {
        struct Generator: RandomNumberGenerator {
            var seed: UInt64 = 12
            mutating func next() -> UInt64 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return seed
            }
        }
        var rng = Generator()
        for level in 0..<5 {
            var layouts = Set<[Int]>()
            for _ in 0..<64 {
                var board = StarTrail.Board(level: level, using: &rng)
                layouts.insert(board.solution)
                XCTAssertFalse(board.solved)
                XCTAssertGreaterThanOrEqual(board.budget, level + 2)
                for tile in board.order { XCTAssertEqual(board.tile(at: board.center(tile)), tile) }
                for _ in 0..<board.budget {
                    let tile = try XCTUnwrap(board.hint)
                    board.rotate(tile)
                }
                XCTAssertNil(board.hint)
                XCTAssertEqual(board.powered, Set(board.order))
                XCTAssertTrue(board.solved)
            }
            if level > 0 { XCTAssertGreaterThan(layouts.count, 1) }
        }
    }
}
