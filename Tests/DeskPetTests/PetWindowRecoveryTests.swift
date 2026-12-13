import AppKit
import XCTest
@testable import DeskPet

final class PetWindowRecoveryTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
        let visible = UserDefaults.standard.object(forKey: "petVisible")
        Prefs.visible = true
        addTeardownBlock {
            if let visible {
                UserDefaults.standard.set(visible, forKey: "petVisible")
            } else {
                UserDefaults.standard.removeObject(forKey: "petVisible")
            }
        }
    }

    func testShowRestoresWindowEvenWhenLogicalVisibilityIsUnchanged() throws {
        let brain = try makeBrain()
        brain.showPet()
        XCTAssertFalse(brain.isHidden)
        brain.window.orderOut(nil)
        XCTAssertFalse(brain.window.isVisible)

        brain.showPet()

        XCTAssertTrue(brain.window.isVisible)
        XCTAssertFalse(brain.isHidden)
    }

    func testShowRepaintsAndRestoresMouseInput() throws {
        let brain = try makeBrain()
        let view = try XCTUnwrap(brain.window.contentView as? PetView)
        view.cgImage = nil
        brain.window.alphaValue = 0
        brain.window.ignoresMouseEvents = true

        brain.showPet()

        XCTAssertNotNil(view.cgImage)
        XCTAssertEqual(brain.window.alphaValue, 1)
        XCTAssertFalse(brain.window.ignoresMouseEvents)
        XCTAssertTrue(brain.window.isVisible)
    }

    func testTickRestoresUnexpectedlyOrderedOutWindow() throws {
        let brain = try makeBrain()
        brain.start()
        brain.window.orderOut(nil)

        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))

        XCTAssertTrue(brain.window.isVisible)
        XCTAssertFalse(brain.isHidden)
    }

    func testTickKeepsIntentionallyHiddenPetHidden() throws {
        let brain = try makeBrain()
        brain.start()
        brain.hidePet()

        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))

        XCTAssertTrue(brain.isHidden)
        XCTAssertFalse(brain.window.isVisible)
    }

    func testSpaceChangeRestoresPresentation() throws {
        let brain = try makeBrain()
        brain.showPet()
        brain.window.orderOut(nil)

        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )

        XCTAssertTrue(brain.window.isVisible)
    }

    func testWakeDoesNotShowIntentionallyHiddenPet() throws {
        let brain = try makeBrain()
        brain.hidePet()

        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.screensDidWakeNotification, object: nil
        )

        XCTAssertTrue(brain.isHidden)
        XCTAssertFalse(brain.window.isVisible)
    }

    private func makeBrain() throws -> PetBrain {
        let url = try PetPackFixture.make(in: self)
        let brain = PetBrain(pack: try PetPackLoader.load(at: url))
        addTeardownBlock { brain.hidePet() }
        return brain
    }
}
