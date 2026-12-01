import CoreGraphics
import Foundation
import XCTest
@testable import DeskPet

final class ActivityAreaTests: XCTestCase {
    private let screen = CGRect(x: -1600, y: 40, width: 1200, height: 800)

    func testDisplayBoundaryContainsWindowAfterOriginSnapping() {
        let frame = CGRect(x: 0, y: 89, width: 1920, height: 961)
        let area = ActivityArea(screenNumber: 1, normalizedRect: CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5))
        let bounds = area.displayRect(in: frame, minimumSize: CGSize(width: 144, height: 168))
        XCTAssertEqual(bounds, CGRect(x: 384, y: 281, width: 960, height: 481))
        XCTAssertTrue(bounds.contains(CGRect(x: 888, y: 281, width: 144, height: 168)))
    }

    func testDisplayAlignmentIgnoresFloatingPointNoiseAtIntegralEdges() {
        let area = ActivityArea(screenNumber: 1, normalizedRect: CGRect(x: 0.4 - 1e-16, y: 0.3 + 1e-16, width: 0.3, height: 0.2))
        XCTAssertEqual(area.displayRect(in: CGRect(x: 0, y: 0, width: 1000, height: 1000), minimumSize: .zero),
                       CGRect(x: 400, y: 300, width: 300, height: 200))
    }

    func testDisplayAlignmentPreservesPetSizeAndVisibleBounds() {
        let area = ActivityArea(screenNumber: 1, normalizedRect: CGRect(x: 0.001, y: 0.999, width: 0.001, height: 0.001))
        let bounds = area.displayRect(in: screen, minimumSize: CGSize(width: 128, height: 144))
        XCTAssertTrue(screen.contains(bounds))
        XCTAssertGreaterThanOrEqual(bounds.width, 128)
        XCTAssertGreaterThanOrEqual(bounds.height, 144)
        XCTAssertEqual(bounds.minY, bounds.minY.rounded())
    }

    func testNormalizesRelativeToVisibleFrame() {
        let area = ActivityArea(screenNumber: 7, rectangle: CGRect(x: -1300, y: 240, width: 600, height: 400), screenFrame: screen)
        XCTAssertEqual(area.screenNumber, 7)
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
    }

    func testResolvesNegativeScreenCoordinates() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertEqual(area.resolved(in: screen, minimumSize: .zero), CGRect(x: -1300, y: 240, width: 600, height: 400))
    }

    func testStandardizesReversedDragRectangle() {
        let area = ActivityArea(screenNumber: 7, rectangle: CGRect(x: -700, y: 640, width: -600, height: -400), screenFrame: screen)
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
    }

    func testClipsRectangleToVisibleFrame() {
        let area = ActivityArea(screenNumber: 7, rectangle: CGRect(x: -1800, y: -160, width: 800, height: 600), screenFrame: screen)
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0, y: 0, width: 0.5, height: 0.5))
    }

    func testClipsNormalizedRectangle() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: -0.5, y: 0.5, width: 2, height: 1))
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0, y: 0.5, width: 1, height: 0.5))
    }

    func testStandardizesNormalizedNegativeSize() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0.75, y: 0.75, width: -0.5, height: -0.5))
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
    }

    func testExpandsSmallAreaAroundCenterForPet() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0.5, y: 0.5, width: 0.01, height: 0.01))
        let rect = area.resolved(in: screen, minimumSize: CGSize(width: 200, height: 180))
        XCTAssertEqual(rect.size, CGSize(width: 200, height: 180))
        XCTAssertEqual(rect.midX, -994, accuracy: 0.00001)
        XCTAssertEqual(rect.midY, 444, accuracy: 0.00001)
    }

    func testExpansionStaysInsideAtEveryCorner() {
        for x in [0.0, 0.99] {
            for y in [0.0, 0.99] {
                let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: x, y: y, width: 0.01, height: 0.01))
                let rect = area.resolved(in: screen, minimumSize: CGSize(width: 240, height: 200))
                XCTAssertEqual(rect.size, CGSize(width: 240, height: 200))
                XCTAssertTrue(screen.contains(rect))
            }
        }
    }

    func testPetLargerThanDisplayCapsAreaAtDisplay() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0.5, y: 0.5, width: 0.1, height: 0.1))
        XCTAssertEqual(area.resolved(in: screen, minimumSize: CGSize(width: 5000, height: 5000)), screen)
    }

    func testResolutionRevalidatesAfterScreenOrPetSizeChanges() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        let smallerScreen = CGRect(x: 100, y: -900, width: 300, height: 200)
        let rect = area.resolved(in: smallerScreen, minimumSize: CGSize(width: 280, height: 180))
        XCTAssertEqual(rect.size, CGSize(width: 280, height: 180))
        XCTAssertTrue(smallerScreen.contains(rect))
        XCTAssertEqual(area.screenNumber, 7) // Display fallback and selection belong to Brain.
    }

    func testRejectsZeroAreaAndNonIntersectingSelections() {
        for rect in [CGRect.zero, CGRect(x: 0, y: 0, width: 0, height: 1), CGRect(x: 2, y: 2, width: 1, height: 1)] {
            XCTAssertFalse(ActivityArea(screenNumber: 7, normalizedRect: rect).isValid)
        }
        XCTAssertFalse(ActivityArea(screenNumber: 7, rectangle: CGRect(x: 100, y: 100, width: 30, height: 30), screenFrame: screen).isValid)
    }

    func testRejectsNonFiniteCoordinatesAndOverflow() {
        for value in [CGFloat.nan, .infinity, -.infinity, .greatestFiniteMagnitude] {
            let rect = CGRect(x: value, y: 0, width: value, height: 1)
            XCTAssertFalse(ActivityArea(screenNumber: 7, normalizedRect: rect).isValid)
            XCTAssertFalse(ActivityArea(screenNumber: 7, rectangle: rect, screenFrame: screen).isValid)
        }
    }

    func testInvalidAreaResolvesToFullVisibleFrame() {
        let invalid = ActivityArea(screenNumber: 7, normalizedRect: .zero)
        XCTAssertEqual(invalid.resolved(in: screen, minimumSize: .zero), screen)
    }

    func testInvalidScreenReturnsEmptyResolution() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(area.resolved(in: .zero, minimumSize: .zero), .zero)
        XCTAssertFalse(ActivityArea(screenNumber: 7, rectangle: screen, screenFrame: .zero).isValid)
    }

    func testInvalidMinimumSizeDoesNotPoisonGeometry() {
        let area = ActivityArea(screenNumber: 7, normalizedRect: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertEqual(area.resolved(in: screen, minimumSize: CGSize(width: CGFloat.nan, height: -10)), screen)
    }

    func testJSONRoundTripPreservesDisplayAndCoordinates() throws {
        let area = ActivityArea(screenNumber: UInt32.max, normalizedRect: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5))
        XCTAssertEqual(try JSONDecoder().decode(ActivityArea.self, from: JSONEncoder().encode(area)), area)
    }

    func testDecoderRejectsEmptyAndMalformedData() throws {
        let invalid = ActivityArea(screenNumber: 7, normalizedRect: .zero)
        XCTAssertThrowsError(try JSONDecoder().decode(ActivityArea.self, from: JSONEncoder().encode(invalid)))
        for json in ["{}", "null", "{\"screenNumber\":-1}", "garbage"] {
            XCTAssertThrowsError(try JSONDecoder().decode(ActivityArea.self, from: Data(json.utf8)))
        }
    }

    func testDecodeReclipsUntrustedNormalizedCoordinates() throws {
        let data = try JSONSerialization.data(withJSONObject: ["screenNumber": 9, "normalizedRect": [[-0.5, 0.5], [2, 1]]])
        let area = try JSONDecoder().decode(ActivityArea.self, from: data)
        XCTAssertEqual(area.normalizedRect, CGRect(x: 0, y: 0.5, width: 1, height: 0.5))
    }
}
