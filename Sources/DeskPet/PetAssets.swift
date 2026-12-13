import CoreGraphics
import Foundation
import ImageIO

/// Loads a pack's PNG frames and rasterises them at an integer scale,
/// with optional horizontal mirroring and vertical squash/stretch.
final class PetAssets {
    let pack: PetPack
    private let cacheBudget: Int
    private(set) var cachedBytes = 0
    private var cache: [Key: CGImage] = [:]
    private var insertionOrder: [Key] = []
    private var failures: Set<String> = []

    private enum Key: Hashable {
        case source(String)
        case rendered(String, Int, Facing, Int)
    }

    init(pack: PetPack, cacheBudget: Int = 64 * 1024 * 1024) {
        self.pack = pack
        self.cacheBudget = max(0, cacheBudget)
    }

    // Bound both raster bytes and bookkeeping for packs with many tiny frames.
    private func remember(_ image: CGImage, for key: Key) {
        guard image.height > 0, image.bytesPerRow > 0,
              image.bytesPerRow <= cacheBudget / image.height else { return }
        let cost = image.bytesPerRow * image.height
        while cachedBytes > cacheBudget - cost || insertionOrder.count >= 512 {
            let oldest = insertionOrder.removeFirst()
            if let removed = cache.removeValue(forKey: oldest) {
                cachedBytes -= removed.bytesPerRow * removed.height
            }
        }
        cache[key] = image
        insertionOrder.append(key)
        cachedBytes += cost
    }

    // Check by division before multiplying untrusted dimensions or device scales.
    static func canRender(width: Int, height: Int, scale: Int) -> Bool {
        guard width > 0, height > 0, scale > 0,
              width <= 8192 / scale, height <= 8192 / scale else { return false }
        return width * scale <= (16 * 1024 * 1024) / (height * scale)
    }

    func sourceImage(path: String) -> CGImage? {
        if let cached = cache[.source(path)] { return cached }
        guard !failures.contains(path) else { return nil }

        let url = pack.frameURL(path)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let size = PetPackLoader.imageSize(of: source),
              size.width == pack.canvasWidth, size.height == pack.canvasHeight,
              Self.canRender(width: size.width, height: size.height, scale: 1),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            failures.insert(path)
            return nil
        }
        remember(image, for: .source(path))
        return image
    }

    /// `scale` is device pixels per art pixel; `verticalScale` around the bottom.
    func image(
        path: String,
        scale: Int,
        facing: Facing,
        verticalScale: CGFloat = 1
    ) -> CGImage? {
        guard Self.canRender(width: pack.canvasWidth, height: pack.canvasHeight, scale: scale),
              verticalScale.isFinite else { return nil }

        let squashValue = pack.squashStretch ? verticalScale : 1
        let clampedSquash = min(max(squashValue, 0.6), 1.2)
        let squashPercent = Int((clampedSquash * 100).rounded())
        let key = Key.rendered(path, scale, facing, squashPercent)

        if let cached = cache[key] { return cached }
        guard let source = sourceImage(path: path) else { return nil }

        let width = pack.canvasWidth * scale
        let height = pack.canvasHeight * scale
        guard let context = CGContext(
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
        remember(image, for: key)
        return image
    }
}
