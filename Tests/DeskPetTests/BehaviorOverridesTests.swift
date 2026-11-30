import Foundation
import XCTest
@testable import DeskPet

final class BehaviorOverridesTests: XCTestCase {
    func testLegacyBehaviorOverridesDecodeNewFlagAsNil() throws {
        let data = Data(#"{"walkSpeed":88,"autoSleep":false,"sleepAfter":120,"jumpVelocity":640}"#.utf8)
        let overrides = try JSONDecoder().decode(BehaviorOverrides.self, from: data)

        XCTAssertEqual(overrides.walkSpeed, 88)
        XCTAssertEqual(overrides.autoSleep, false)
        XCTAssertEqual(overrides.sleepAfter, 120)
        XCTAssertEqual(overrides.jumpVelocity, 640)
        XCTAssertNil(overrides.idleActionsEnabled)
        let behavior = ResolvedBehavior().applying(overrides)
        XCTAssertTrue(behavior.idleActionsEnabled)
        XCTAssertEqual(behavior.walkSpeed, 88)
        XCTAssertNil(behavior.sleepAfter)
        XCTAssertEqual(behavior.jumpVelocity, 640)
    }

    func testLegacyNestedPetOverridesDecodeWithoutNewFlag() throws {
        let data = Data(#"{"behavior":{"walkSpeed":88,"autoSleep":true,"sleepAfter":120,"jumpVelocity":640}}"#.utf8)
        let overrides = try JSONDecoder().decode(PetOverrides.self, from: data)

        let behavior = try XCTUnwrap(overrides.behavior)
        XCTAssertNil(behavior.idleActionsEnabled)
        XCTAssertEqual(behavior.walkSpeed, 88)
        XCTAssertEqual(behavior.autoSleep, true)
        XCTAssertEqual(behavior.sleepAfter, 120)
        XCTAssertEqual(behavior.jumpVelocity, 640)
    }

    func testDecodedIdleActionsOverrideTogglesResolvedBehavior() throws {
        for enabled in [false, true] {
            let data = try JSONSerialization.data(withJSONObject: ["idleActionsEnabled": enabled])
            let overrides = try JSONDecoder().decode(BehaviorOverrides.self, from: data)
            var original = ResolvedBehavior()
            original.idleActionsEnabled = !enabled
            original.idleActionEvery = 4...8
            original.walkSpeed = 77

            let resolved = original.applying(overrides)
            XCTAssertEqual(overrides.idleActionsEnabled, enabled)
            XCTAssertEqual(resolved.idleActionsEnabled, enabled)
            XCTAssertEqual(resolved.idleActionEvery, 4...8)
            XCTAssertEqual(resolved.walkSpeed, 77)
            let roundTrip = try JSONDecoder().decode(
                BehaviorOverrides.self, from: JSONEncoder().encode(overrides)
            )
            XCTAssertEqual(roundTrip, overrides)
        }
    }

    func testMissingIdleActionsOverridePreservesDisabledPackBehavior() throws {
        let legacy = try JSONDecoder().decode(BehaviorOverrides.self, from: Data("{}".utf8))
        var original = ResolvedBehavior()
        original.idleActionsEnabled = false

        XCTAssertNil(legacy.idleActionsEnabled)
        XCTAssertFalse(original.applying(legacy).idleActionsEnabled)
        XCTAssertFalse(original.applying(nil).idleActionsEnabled)
    }
}
