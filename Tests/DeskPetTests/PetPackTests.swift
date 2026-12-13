import XCTest
@testable import DeskPet

final class PetPackTests: XCTestCase {
    func testLegacyManifestWithoutNewFieldsUsesCompatibleDefaults() throws {
        let url = try PetPackFixture.make(in: self)
        let pack = try PetPackLoader.load(at: url)

        XCTAssertNil(pack.manifest.idleActions)
        XCTAssertNil(pack.manifest.rendering)
        XCTAssertNil(pack.manifest.behavior)
        XCTAssertTrue(pack.idleActions.isEmpty)
        XCTAssertTrue(pack.proceduralMotion)
        XCTAssertTrue(pack.behavior.idleActionsEnabled)
        XCTAssertEqual(pack.behavior.idleActionEvery, 8...16)
    }

    func testLegacyRenderingAndBehaviorKeepNewFieldDefaults() throws {
        let url = try PetPackFixture.make(
            in: self,
            rendering: ["defaultScale": 2, "squashStretch": false],
            behavior: ["walkSpeed": 75]
        )
        let pack = try PetPackLoader.load(at: url)

        XCTAssertNil(pack.manifest.rendering?.proceduralMotion)
        XCTAssertNil(pack.manifest.behavior?.idleActionsEnabled)
        XCTAssertNil(pack.manifest.behavior?.idleActionEvery)
        XCTAssertTrue(pack.idleActions.isEmpty)
        XCTAssertTrue(pack.proceduralMotion)
        XCTAssertTrue(pack.behavior.idleActionsEnabled)
        XCTAssertEqual(pack.behavior.idleActionEvery, 8...16)
        XCTAssertEqual(pack.defaultScale, 2)
        XCTAssertFalse(pack.squashStretch)
        XCTAssertEqual(pack.behavior.walkSpeed, 75)
    }

    func testNewManifestFieldsDecodeAndResolveFromRealFixture() throws {
        let url = try PetPackFixture.make(
            in: self,
            idleActions: [
                ["animation": "wave", "weight": 2.5, "cooldown": 7],
                ["animation": "stretch", "weight": 4, "cooldown": 0],
            ],
            rendering: ["proceduralMotion": false],
            behavior: ["idleActionsEnabled": false, "idleActionEvery": ["min": 3, "max": 9]],
            animations: PetPackFixture.actionAnimations
        )
        let pack = try PetPackLoader.load(at: url)

        XCTAssertEqual(pack.canvasWidth, 1)
        XCTAssertEqual(pack.canvasHeight, 1)
        XCTAssertEqual(pack.manifest.idleActions?.map(\.animation), ["wave", "stretch"])
        XCTAssertEqual(pack.manifest.idleActions?.first?.weight, 2.5)
        XCTAssertEqual(pack.manifest.idleActions?.first?.cooldown, 7)
        XCTAssertEqual(pack.manifest.rendering?.proceduralMotion, false)
        XCTAssertEqual(pack.manifest.behavior?.idleActionsEnabled, false)
        XCTAssertEqual(pack.manifest.behavior?.idleActionEvery?.min, 3)
        XCTAssertEqual(pack.manifest.behavior?.idleActionEvery?.max, 9)
        XCTAssertFalse(pack.proceduralMotion)
        XCTAssertFalse(pack.behavior.idleActionsEnabled)
        XCTAssertEqual(pack.behavior.idleActionEvery, 3...9)
        XCTAssertEqual(pack.idleActions, [
            IdleAction(animation: "wave", weight: 2.5, cooldown: 7, duration: 1.5),
            IdleAction(animation: "stretch", weight: 4, cooldown: 0, duration: 0.5),
        ])
        let issues = PetPackLoader.validate(at: url)
        XCTAssertFalse(issues.contains { $0.severity == .error })
        XCTAssertFalse(issues.contains { $0.message.contains("未知动画名") })
    }

    func testOmittedActionWeightAndCooldownUseDefaults() throws {
        let url = try PetPackFixture.make(
            in: self,
            idleActions: [["animation": "wave"]],
            animations: PetPackFixture.actionAnimations
        )
        let pack = try PetPackLoader.load(at: url)

        XCTAssertNil(pack.manifest.idleActions?.first?.weight)
        XCTAssertNil(pack.manifest.idleActions?.first?.cooldown)
        XCTAssertEqual(pack.idleActions, [
            IdleAction(animation: "wave", weight: 1, cooldown: 30, duration: 1.5),
        ])
    }

    func testLoaderRejectsIdleActionReferencingCoreAnimation() throws {
        try assertInvalidActions(
            [["animation": "idle"]],
            expectedMessage: "idleActions 不能引用核心动画 idle"
        )
    }

    func testLoaderRejectsIdleActionReferencingMissingAnimation() throws {
        try assertInvalidActions(
            [["animation": "missing"]],
            expectedMessage: "idleActions 引用了不存在的动画 missing"
        )
    }

    func testLoaderRejectsDuplicateIdleActionReferences() throws {
        try assertInvalidActions(
            [["animation": "wave", "weight": 1], ["animation": "wave", "weight": 2]],
            expectedMessage: "idleActions 重复引用 wave"
        )
    }

    func testLoaderRejectsNonPositiveActionWeights() throws {
        for weight in [0.0, -1.0] {
            try assertInvalidActions(
                [["animation": "wave", "weight": weight]],
                expectedMessage: "idleActions.wave.weight 必须大于 0"
            )
        }
    }

    func testLoaderRejectsNegativeActionCooldown() throws {
        try assertInvalidActions(
            [["animation": "wave", "cooldown": -1]],
            expectedMessage: "idleActions.wave.cooldown 不能为负数"
        )
    }

    func testLoaderRejectsNonPositiveIdleActionIntervals() throws {
        for (minimum, maximum) in [(0, 5), (-1, 5), (2, 0), (2, -1)] {
            let url = try PetPackFixture.make(
                in: self,
                behavior: ["idleActionEvery": ["min": minimum, "max": maximum]]
            )
            assertRejected(url, expectedMessage: "behavior.idleActionEvery 必须为正数范围")
        }
    }

    func testSourceAndRenderedFramesShareCacheBudget() throws {
        let pack = try PetPackLoader.load(at: PetPackFixture.make(in: self))
        let assets = PetAssets(pack: pack, cacheBudget: 64)
        let first = try XCTUnwrap(assets.image(path: "frames/idle.png", scale: 4, facing: .right))
        XCTAssertEqual(assets.cachedBytes, 64)
        XCTAssertTrue(assets.image(path: "frames/idle.png", scale: 4, facing: .right) === first)
        XCTAssertNotNil(assets.image(path: "frames/idle.png", scale: 4, facing: .left))
        XCTAssertEqual(assets.cachedBytes, 64)
        let reloaded = try XCTUnwrap(assets.image(path: "frames/idle.png", scale: 4, facing: .right))
        XCTAssertFalse(reloaded === first)
        let uncached = PetAssets(pack: pack, cacheBudget: 0)
        XCTAssertNotNil(uncached.image(path: "frames/idle.png", scale: 4, facing: .right))
        XCTAssertEqual(uncached.cachedBytes, 0)
    }

    func testOversizedFramesRejectedBeforeDecodingOrAllocation() throws {
        XCTAssertTrue(PetAssets.canRender(width: 512, height: 512, scale: 8))
        XCTAssertFalse(PetAssets.canRender(width: 513, height: 512, scale: 8))
        XCTAssertFalse(PetAssets.canRender(width: 8193, height: 1, scale: 1))
        XCTAssertFalse(PetAssets.canRender(width: Int.max, height: 2, scale: 2))
        let pack = try PetPackLoader.load(at: PetPackFixture.make(in: self))
        let assets = PetAssets(pack: pack)
        for scale in [Int.min, 0, 4097, Int.max] {
            XCTAssertNil(assets.image(path: "frames/idle.png", scale: scale, facing: .right))
        }
        XCTAssertNil(assets.image(path: "frames/idle.png", scale: 1, facing: .right, verticalScale: .nan))
        XCTAssertEqual(assets.cachedBytes, 0)
    }

    func testLoaderRejectsOversizedCanvas() throws {
        let url = try PetPackFixture.make(in: self)
        let file = url.appendingPathComponent("pet.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["canvas"] = ["width": 8192, "height": 8192]
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        assertRejected(url, expectedMessage: "canvas 超出单帧渲染上限")
    }

    private func assertInvalidActions(
        _ actions: [[String: Any]],
        expectedMessage: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let url = try PetPackFixture.make(
            in: self,
            idleActions: actions,
            animations: PetPackFixture.actionAnimations
        )
        assertRejected(url, expectedMessage: expectedMessage, file: file, line: line)
    }

    private func assertRejected(
        _ url: URL,
        expectedMessage: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let issues = PetPackLoader.validate(at: url)
        XCTAssertTrue(
            issues.contains { $0.severity == .error && $0.message == expectedMessage },
            "Expected \(expectedMessage); got \(issues)", file: file, line: line
        )
        XCTAssertThrowsError(try PetPackLoader.load(at: url), file: file, line: line) { error in
            guard let loadError = error as? PetPackLoadError else {
                XCTFail("Expected PetPackLoadError; got \(error)", file: file, line: line)
                return
            }
            XCTAssertTrue(
                loadError.issues.contains { $0.severity == .error && $0.message == expectedMessage },
                "Expected \(expectedMessage); got \(loadError.issues)", file: file, line: line
            )
        }
    }
}
