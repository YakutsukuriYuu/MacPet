import CoreGraphics
import Foundation
import ImageIO
import XCTest

/// Tiny, independent packs exercise the real loader without using example assets.
enum PetPackFixture {
    static let waveFrames = ["frames/wave0.png", "frames/wave1.png", "frames/wave2.png"]
    static let actionAnimations: [String: [String: Any]] = [
        "wave": ["frames": waveFrames, "fps": 2.0, "loop": true],
        "stretch": ["frames": ["frames/stretch0.png", "frames/stretch1.png"], "fps": 4.0],
    ]

    static func make(
        in testCase: XCTestCase,
        idleActions: [[String: Any]]? = nil,
        rendering: [String: Any]? = nil,
        behavior: [String: Any]? = nil,
        animations customAnimations: [String: [String: Any]] = [:]
    ) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DeskPetTests-\(UUID().uuidString)", isDirectory: true)
        let url = root.appendingPathComponent("fixture", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        testCase.addTeardownBlock {
            try FileManager.default.removeItem(at: root)
        }

        var animations: [String: [String: Any]] = [
            "idle": ["frames": ["frames/idle.png"], "fps": 2.0, "loop": true],
        ]
        animations.merge(customAnimations) { _, new in new }
        var manifest: [String: Any] = [
            "formatVersion": 1,
            "id": "fixture",
            "name": "Test pet",
            "canvas": ["width": 1, "height": 1],
            "animations": animations,
        ]
        if let idleActions { manifest["idleActions"] = idleActions }
        if let rendering { manifest["rendering"] = rendering }
        if let behavior { manifest["behavior"] = behavior }

        let pixel = try pngPixel()
        let frames = Set(animations.values.flatMap { $0["frames"] as? [String] ?? [] })
        for frame in frames {
            let frameURL = url.appendingPathComponent(frame)
            try FileManager.default.createDirectory(
                at: frameURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try pixel.write(to: frameURL)
        }
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
            .write(to: url.appendingPathComponent("pet.json"))
        return url
    }

    private static func pngPixel() throws -> Data {
        let context = try XCTUnwrap(CGContext(
            data: nil,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        let image = try XCTUnwrap(context.makeImage())
        let data = NSMutableData()
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
        )
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "DeskPetTests.Fixture", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Could not encode the fixture PNG",
            ])
        }
        return data as Data
    }
}
