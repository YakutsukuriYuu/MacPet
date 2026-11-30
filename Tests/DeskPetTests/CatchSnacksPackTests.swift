import CoreGraphics
import Foundation
import ImageIO
import XCTest
@testable import DeskPet

final class CatchSnacksPackTests: XCTestCase {
    func testLegacyPackUsesDefaultCatchSnacksStyle() throws {
        let url = try PetPackFixture.make(in: self)
        let pack = try PetPackLoader.load(at: url)

        XCTAssertNil(pack.manifest.games)
        XCTAssertNil(pack.catchSnacks.snackImageURL)
        XCTAssertNil(pack.catchSnacks.bonusImageURL)
        XCTAssertEqual(pack.catchSnacks.catchAnimation, "happy")
        XCTAssertTrue(pack.catchSnacks.finishLines.isEmpty)
        XCTAssertFalse(PetPackLoader.validate(at: url).contains { $0.severity == .error })
    }

    func testGamePNGsCanHaveDifferentDimensionsFromCanvasAndEachOther() throws {
        let url = try makePack([
            "snackImage": "games/snack.png",
            "bonusImage": "games/bonus.png",
        ])
        try writeImage(at: url.appendingPathComponent("games/snack.png"), width: 2, height: 3)
        try writeImage(at: url.appendingPathComponent("games/bonus.png"), width: 4, height: 2)
        let pack = try PetPackLoader.load(at: url)

        XCTAssertEqual(pack.canvasWidth, 1)
        XCTAssertEqual(pack.canvasHeight, 1)
        XCTAssertEqual(pack.catchSnacks.snackImageURL, url.appendingPathComponent("games/snack.png"))
        XCTAssertEqual(pack.catchSnacks.bonusImageURL, url.appendingPathComponent("games/bonus.png"))
        XCTAssertFalse(PetPackLoader.validate(at: url).contains { $0.severity == .error })
    }

    func testCustomCatchAnimationIsRecognizedAndMissingReferenceIsRejected() throws {
        let url = try makePack(
            ["catchAnimation": "celebrate"],
            animations: ["celebrate": ["frames": ["frames/celebrate.png"], "fps": 4.0]]
        )
        let pack = try PetPackLoader.load(at: url)
        XCTAssertNil(pack.manifest.idleActions)
        XCTAssertEqual(pack.catchSnacks.catchAnimation, "celebrate")
        XCTAssertNotNil(pack.animation("celebrate"))
        let issues = PetPackLoader.validate(at: url)
        XCTAssertFalse(issues.contains { $0.severity == .error })
        XCTAssertFalse(issues.contains { $0.message.contains("未知动画名 celebrate") })

        let missingURL = try makePack(["catchAnimation": "missing"])
        assertRejected(
            missingURL,
            expectedMessage: "games.catchSnacks.catchAnimation 引用了不存在的动画 missing"
        )
    }

    func testMissingSnackAndBonusImagesAreRejected() throws {
        for field in ["snackImage", "bonusImage"] {
            let url = try makePack([field: "games/missing.png"])
            assertRejected(url, expectedMessage: "无法读取游戏图片：games/missing.png")
        }
    }

    func testSnackAndBonusImagePathsCannotEscapePackEvenWhenImageExists() throws {
        for field in ["snackImage", "bonusImage"] {
            let url = try makePack([field: "../outside.png"])
            try FileManager.default.copyItem(
                at: url.appendingPathComponent("frames/idle.png"),
                to: url.deletingLastPathComponent().appendingPathComponent("outside.png")
            )
            assertRejected(
                url,
                expectedMessage: "games.catchSnacks.\(field) 路径越界：../outside.png"
            )
        }
    }

    func testDecodableNonPNGGameImagesAreRejectedForBothImageFields() throws {
        for field in ["snackImage", "bonusImage"] {
            let url = try makePack([field: "games/item.jpg"])
            let imageURL = url.appendingPathComponent("games/item.jpg")
            try writeImage(at: imageURL, width: 2, height: 2, type: "public.jpeg")
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(imageURL as CFURL, nil))
            XCTAssertNotNil(CGImageSourceCreateImageAtIndex(source, 0, nil))
            assertRejected(url, expectedMessage: "games.catchSnacks.\(field) 需要 PNG 图片")
        }
    }

    func testFinishLinesTrimWhitespaceDropBlankEntriesAndPreserveOrder() throws {
        let lines = ["", "  \t\n", "  接得真棒！\n", "\t再来一局？  ", "\r\n", "  接得真棒！  "]
        let url = try makePack(["finishLines": lines])
        let pack = try PetPackLoader.load(at: url)
        XCTAssertEqual(pack.catchSnacks.finishLines, ["接得真棒！", "再来一局？", "接得真棒！"])
        XCTAssertEqual(pack.manifest.games?.catchSnacks?.finishLines, lines)

        let blankURL = try makePack(["finishLines": ["", " \t", "\r\n"]])
        XCTAssertTrue(try PetPackLoader.load(at: blankURL).catchSnacks.finishLines.isEmpty)
    }

    private func makePack(
        _ catchSnacks: [String: Any],
        animations: [String: [String: Any]] = [:]
    ) throws -> URL {
        let url = try PetPackFixture.make(in: self, animations: animations)
        let manifestURL = url.appendingPathComponent("pet.json")
        var manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [String: Any]
        )
        manifest["games"] = ["catchSnacks": catchSnacks]
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys]).write(to: manifestURL)
        return url
    }

    private func writeImage(
        at url: URL,
        width: Int,
        height: Int,
        type: String = "public.png"
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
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
