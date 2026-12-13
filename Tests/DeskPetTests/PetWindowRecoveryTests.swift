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

    func testExternalScaleSurvivesDebouncedSettingsEdit() throws {
        preserveDefaults(["petScales", "petOverrides.fixture"])
        let brain = try makeBrain()
        let model = SettingsModel(brain: brain)
        let original = brain.scale
        let other = try XCTUnwrap(brain.scalePresets.first { $0 != original })
        brain.changeScale(other)
        XCTAssertEqual(model.scale, other)
        model.draft.walkSpeed += 1
        model.scheduleApply()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))

        XCTAssertEqual(brain.overrides.behavior?.walkSpeed, model.draft.walkSpeed)
        XCTAssertEqual(brain.scale, other)
        model.changeScale(original)
        XCTAssertEqual(brain.scale, original)
    }

    func testVisibilityRefreshFlushesPendingEditButResetDiscardsIt() throws {
        preserveDefaults(["petScales", "petOverrides.fixture"])
        let brain = try makeBrain()
        let model = SettingsModel(brain: brain)
        let speed = model.draft.walkSpeed + 1
        model.draft.walkSpeed = speed
        model.scheduleApply()
        model.toggleVisibility()
        XCTAssertTrue(model.isHidden)
        XCTAssertEqual(model.draft.walkSpeed, speed)
        XCTAssertEqual(brain.overrides.behavior?.walkSpeed, speed)

        model.draft.walkSpeed += 1
        model.scheduleApply()
        model.reset()
        XCTAssertTrue(brain.overrides.isEmpty)
    }

    func testPendingEditStaysWithOriginalPetOnSwitch() throws {
        preserveDefaults(["petOverrides.fixture"])
        let brain = try makeBrain()
        let model = SettingsModel(brain: brain)
        let url = try PetPackFixture.make(in: self)
        let manifest = url.appendingPathComponent("pet.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any])
        json["id"] = "second-fixture"
        try JSONSerialization.data(withJSONObject: json).write(to: manifest)
        let other = try PetPackLoader.load(at: url)
        let previous = Prefs.overrides(for: other.id)
        let speed = model.draft.walkSpeed + 1
        model.draft.walkSpeed = speed
        model.scheduleApply()
        brain.switchPack(to: other)
        model.refresh()
        XCTAssertEqual(Prefs.overrides(for: "fixture").behavior?.walkSpeed, speed)
        XCTAssertEqual(brain.overrides, previous)
    }

    func testDragCancelsQueuedJumpPastLaunchDeadline() throws {
        let brain = try makeBrain()
        let view = try XCTUnwrap(brain.window.contentView as? PetView)
        let down = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: brain.window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        ))
        brain.start()
        brain.demoJump()
        brain.petView(view, mouseDown: down)
        let point = NSEvent.mouseLocation
        brain.drag(to: CGPoint(x: point.x + 30, y: point.y + 30))
        XCTAssertEqual(brain.activity, .dragging)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
        XCTAssertEqual(brain.activity, .dragging)
    }

    func testRecenterKeepsConfiguredArea() throws {
        preserveDefaults(["activityArea"])
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let number = try XCTUnwrap(screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
        Prefs.activityArea = ActivityArea(screenNumber: number.uint32Value,
                                          normalizedRect: CGRect(x: 0.1, y: 0.2, width: 0.4, height: 0.5))
        let brain = try makeBrain()
        let bounds = brain.activityBounds
        brain.recenter(at: CGPoint(x: screen.frame.maxX - 1, y: screen.frame.midY))
        XCTAssertEqual(brain.activityBounds, bounds)
        XCTAssertEqual(brain.window.frame.midX, bounds.midX, accuracy: 1)
        XCTAssertEqual(brain.window.frame.minY, bounds.minY, accuracy: 1)
    }

    func testRecenterUsesPointerDisplayInsteadOfPreviousDisplay() throws {
        preserveDefaults(["activityArea"])
        Prefs.activityArea = nil
        let brain = try makeBrain()
        let oldBounds = brain.activityBounds
        guard let other = NSScreen.screens.first(where: { !$0.visibleFrame.intersects(oldBounds) }) else {
            throw XCTSkip("Requires two non-mirrored displays")
        }
        let target = other.visibleFrame
        brain.recenter(at: CGPoint(x: target.midX, y: target.midY))
        XCTAssertEqual(brain.activityBounds, target)
        XCTAssertEqual(brain.window.frame.midX, target.midX, accuracy: 1)
        XCTAssertEqual(brain.window.frame.minY, target.minY, accuracy: 1)
    }

    private func preserveDefaults(_ keys: [String]) {
        for key in keys {
            let value = UserDefaults.standard.object(forKey: key)
            addTeardownBlock { UserDefaults.standard.set(value, forKey: key) }
        }
    }

    private func makeBrain() throws -> PetBrain {
        let url = try PetPackFixture.make(in: self)
        let brain = PetBrain(pack: try PetPackLoader.load(at: url))
        addTeardownBlock { brain.hidePet() }
        return brain
    }
}
