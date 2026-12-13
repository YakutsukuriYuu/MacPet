import XCTest
@testable import DeskPet

final class PetAnimatorTests: XCTestCase {
    func testSameAnimationWithNewStartedAtRestartsAtFrameZero() throws {
        let animator = PetAnimator(pack: try actionPack())
        let first = IdleActionPlayback(animation: "wave", startedAt: 100, duration: 1.5)
        XCTAssertEqual(animator.framePath(at: 100.5, playback: first), PetPackFixture.waveFrames[1])
        XCTAssertEqual(animator.framePath(at: 101, playback: first), PetPackFixture.waveFrames[2])

        let second = IdleActionPlayback(animation: "wave", startedAt: 102, duration: 1.5)
        XCTAssertEqual(animator.framePath(at: 102, playback: second), PetPackFixture.waveFrames[0])
        XCTAssertEqual(animator.framePath(at: 102.5, playback: second), PetPackFixture.waveFrames[1])
    }

    func testCustomPlaybackNeverLoopsEvenWhenManifestAnimationLoops() throws {
        let pack = try actionPack()
        XCTAssertEqual(pack.animation("wave")?.loop, true)
        let animator = PetAnimator(pack: pack)
        let playback = IdleActionPlayback(animation: "wave", startedAt: 100, duration: 1.5)

        XCTAssertEqual(animator.framePath(at: 99, playback: playback), PetPackFixture.waveFrames[0])
        for now in [101.0, 101.5, 103.0, 1000.0] {
            XCTAssertEqual(animator.framePath(at: now, playback: playback), PetPackFixture.waveFrames[2])
        }
    }

    func testMissingCustomPlaybackDoesNotFallbackToIdle() throws {
        let animator = PetAnimator(pack: try actionPack())
        XCTAssertEqual(animator.framePath(at: 100, semantic: .idle), "frames/idle.png")
        let missing = IdleActionPlayback(animation: "missing", startedAt: 100, duration: 1)

        XCTAssertNil(animator.framePath(at: 100, playback: missing))
        XCTAssertNil(animator.framePath(at: 101, playback: missing))
    }

    func testLoadedActionPlaysFullFrameCycleThenReturnsToIdle() throws {
        let pack = try actionPack()
        let action = try XCTUnwrap(pack.idleActions.first)
        let animator = PetAnimator(pack: pack)
        var scheduler = IdleActionScheduler()
        XCTAssertEqual(action.duration, 1.5)

        for (now, expectedFrame) in [(10.0, 0), (10.5, 1), (11.0, 2), (11.499, 2)] {
            let playback = try XCTUnwrap(scheduler.update(
                at: now, actions: [action], interval: 3...3, canStart: true,
                selectionUnit: 0, delayUnit: 0
            ))
            XCTAssertEqual(playback.startedAt, 10)
            XCTAssertEqual(animator.framePath(at: now, playback: playback), PetPackFixture.waveFrames[expectedFrame])
        }
        XCTAssertNil(scheduler.update(
            at: 11.5, actions: [action], interval: 3...3, canStart: true,
            selectionUnit: 0, delayUnit: 0
        ))
        XCTAssertNil(scheduler.playback)
        XCTAssertEqual(scheduler.nextActionAt, 14.5)
        XCTAssertEqual(animator.framePath(at: 11.5, semantic: .idle), "frames/idle.png")
    }

    func testWalkCycleFollowsDistanceAcrossBothDiagonalSteps() throws {
        let frames = (0..<8).map { "frames/step\($0).png" }
        let url = try PetPackFixture.make(in: self, animations: [
            "walk": ["frames": frames, "fps": 10, "stridePixels": 12]
        ])
        let animator = PetAnimator(pack: try PetPackLoader.load(at: url))
        for i in 0...16 {
            let distance = Double(i) * 1.5
            XCTAssertEqual(animator.framePath(at: 5, semantic: .walk, walkPixels: distance), frames[i % 8])
        }
        XCTAssertEqual(animator.framePath(at: 8, semantic: .walk, walkPixels: 6), frames[4])
        XCTAssertEqual(animator.framePath(at: 0.2, semantic: .walk), frames[2])
    }

    func testWalkWithoutStrideKeepsFrameRate() throws {
        let url = try PetPackFixture.make(in: self, animations: [
            "walk": ["frames": PetPackFixture.waveFrames, "fps": 2]
        ])
        let animator = PetAnimator(pack: try PetPackLoader.load(at: url))
        XCTAssertEqual(animator.framePath(at: 0.5, semantic: .walk, walkPixels: 0), PetPackFixture.waveFrames[1])
    }

    private func actionPack() throws -> PetPack {
        let url = try PetPackFixture.make(
            in: self,
            idleActions: [["animation": "wave"]],
            animations: PetPackFixture.actionAnimations
        )
        return try PetPackLoader.load(at: url)
    }
}
