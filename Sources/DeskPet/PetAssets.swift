import CoreGraphics
import Foundation
import ImageIO

/// Loads a pack's PNG frames and rasterises them at an integer scale,
/// with optional horizontal mirroring and vertical squash/stretch.
final class PetAssets {
    let pack: PetPack
    private var sources: [String: CGImage] = [:]
    private var cache: [Key: CGImage] = [:]
    private var failures: Set<String> = []

    private struct Key: Hashable {
        let path: String
        let scale: Int
        let facing: Facing
        let squash: Int
    }

    init(pack: PetPack) {
        self.pack = pack
    }

    func sourceImage(path: String) -> CGImage? {
        if let cached = sources[path] { return cached }
        guard !failures.contains(path) else { return nil }

        let url = pack.frameURL(path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            failures.insert(path)
            return nil
        }
        sources[path] = image
        return image
    }

    /// `scale` is device pixels per art pixel; `verticalScale` around the bottom.
    func image(
        path: String,
        scale: Int,
        facing: Facing,
        verticalScale: CGFloat = 1
    ) -> CGImage? {
        guard scale > 0 else { return nil }

        let squashValue = pack.squashStretch ? verticalScale : 1
        let clampedSquash = min(max(squashValue, 0.6), 1.2)
        let squashPercent = Int((clampedSquash * 100).rounded())
        let key = Key(path: path, scale: scale, facing: facing, squash: squashPercent)

        if let cached = cache[key] { return cached }
        guard let source = sourceImage(path: path) else { return nil }

        let width = pack.canvasWidth * scale
        let height = pack.canvasHeight * scale
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .none
        context.setShouldAntialias(false)

        if facing == .left, pack.mirrorForFacing {
            context.translateBy(x: CGFloat(width), y: 0)
            context.scaleBy(x: -1, y: 1)
        }
        context.scaleBy(
            x: CGFloat(scale),
            y: CGFloat(scale) * CGFloat(squashPercent) / 100
        )
        context.draw(
            source,
            in: CGRect(
                x: 0,
                y: 0,
                width: CGFloat(pack.canvasWidth),
                height: CGFloat(pack.canvasHeight)
            )
        )

        guard let image = context.makeImage() else { return nil }
        cache[key] = image
        return image
    }
}
