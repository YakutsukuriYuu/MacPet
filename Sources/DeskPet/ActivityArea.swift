import CoreGraphics
import Foundation

/// Coordinates are relative to a display's visibleFrame, with a bottom-left origin.
struct ActivityArea: Codable, Equatable {
    let screenNumber: UInt32
    let normalizedRect: CGRect

    var isValid: Bool { Self.valid(normalizedRect) }

    init(screenNumber: UInt32, rectangle: CGRect, screenFrame: CGRect) {
        self.screenNumber = screenNumber
        guard Self.valid(screenFrame), Self.finite(rectangle) else {
            normalizedRect = .zero
            return
        }
        let frame = screenFrame.standardized
        let clipped = rectangle.standardized.intersection(frame)
        guard Self.valid(clipped) else {
            normalizedRect = .zero
            return
        }
        normalizedRect = Self.normalized(CGRect(
            x: (clipped.minX - frame.minX) / frame.width,
            y: (clipped.minY - frame.minY) / frame.height,
            width: clipped.width / frame.width,
            height: clipped.height / frame.height
        ))
    }

    init(screenNumber: UInt32, normalizedRect: CGRect) {
        self.screenNumber = screenNumber
        self.normalizedRect = Self.normalized(normalizedRect)
    }

    func resolved(in screenFrame: CGRect, minimumSize: CGSize) -> CGRect {
        guard Self.valid(screenFrame) else { return .zero }
        let frame = screenFrame.standardized
        guard isValid else { return frame }
        let rect = CGRect(
            x: frame.minX + normalizedRect.minX * frame.width,
            y: frame.minY + normalizedRect.minY * frame.height,
            width: normalizedRect.width * frame.width,
            height: normalizedRect.height * frame.height
        )
        let minWidth = minimumSize.width.isFinite ? max(0, minimumSize.width) : 0
        let minHeight = minimumSize.height.isFinite ? max(0, minimumSize.height) : 0
        let width = min(frame.width, max(rect.width, minWidth))
        let height = min(frame.height, max(rect.height, minHeight))
        return CGRect(
            x: min(max(rect.midX - width / 2, frame.minX), frame.maxX - width),
            y: min(max(rect.midY - height / 2, frame.minY), frame.maxY - height),
            width: width, height: height
        )
    }

    /// NSWindow snaps origins to the display grid; align the effective boundary as well.
    func displayRect(in screenFrame: CGRect, minimumSize: CGSize) -> CGRect {
        let rect = resolved(in: screenFrame, minimumSize: minimumSize)
        guard !rect.isEmpty else { return .zero }
        let epsilon: CGFloat = 0.0000001
        let x = (rect.minX + epsilon).rounded(.down)
        let y = (rect.minY + epsilon).rounded(.down)
        let right = (rect.maxX - epsilon).rounded(.up)
        let top = (rect.maxY - epsilon).rounded(.up)
        return CGRect(x: x, y: y, width: right - x, height: top - y)
            .intersection(screenFrame)
    }

    private enum CodingKeys: String, CodingKey { case screenNumber, normalizedRect }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let number = try values.decode(UInt32.self, forKey: .screenNumber)
        let rect = try values.decode(CGRect.self, forKey: .normalizedRect)
        self.init(screenNumber: number, normalizedRect: rect)
        guard isValid else {
            throw DecodingError.dataCorruptedError(
                forKey: .normalizedRect, in: values, debugDescription: "Invalid activity area"
            )
        }
    }

    private static func normalized(_ rect: CGRect) -> CGRect {
        guard finite(rect) else { return .zero }
        let clipped = rect.standardized.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return valid(clipped) ? clipped : .zero
    }

    private static func finite(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite && rect.origin.y.isFinite
            && rect.width.isFinite && rect.height.isFinite
            && (rect.origin.x + rect.width).isFinite && (rect.origin.y + rect.height).isFinite
    }

    private static func valid(_ rect: CGRect) -> Bool {
        finite(rect) && abs(rect.width) > 0 && abs(rect.height) > 0
    }
}
