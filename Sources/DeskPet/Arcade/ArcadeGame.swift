import SwiftUI

enum ArcadeInput {
    case press(CGPoint), release, move(CGPoint), action
}

/// Scene coordinates are always 720 × 360, measured from the upper left.
protocol ArcadeGame: AnyObject {
    var score: Int { get }
    var finished: Bool { get }
    var status: String { get }
    func step(_ dt: Double)
    func input(_ event: ArcadeInput)
    func draw(_ context: inout GraphicsContext, pet: ArcadePet)
}

enum ArcadeTitle: String, CaseIterable {
    case rooftop, fishing, stars

    var name: String {
        switch self {
        case .rooftop: return "屋顶追星"
        case .fishing: return "潮汐钓场"
        case .stars: return "星灯小径"
        }
    }

    var symbol: String {
        switch self {
        case .rooftop: return "figure.run"
        case .fishing: return "fish.fill"
        case .stars: return "sparkles"
        }
    }

    var hint: String {
        switch self {
        case .rooftop: return "点击或按空格跳跃，空中再按一次可二段跳。越过障碍，沿途收集星星。"
        case .fishing: return "咬钩时按住鼠标或空格收线，张力过高就松手，别让鱼线太松。"
        case .stars: return "点击方块旋转线路，把电源接到星灯。按空格获取提示。"
        }
    }

    func makeGame() -> ArcadeGame {
        switch self {
        case .rooftop: return RooftopRun()
        case .fishing: return TideFishing()
        case .stars: return StarTrail()
        }
    }

    func background() -> NSImage? {
        let file = "Arcade/\(rawValue).png"
        let urls = [Bundle.main.resourceURL, URL(fileURLWithPath: "Resources", isDirectory: true)]
        for case let root? in urls {
            if let image = NSImage(contentsOf: root.appendingPathComponent(file)) { return image }
        }
        return nil
    }
}

/// Read the same authored sprites as the desktop without changing its animation clock.
final class ArcadePet {
    private let assets: PetAssets
    init(pack: PetPack) { assets = PetAssets(pack: pack, cacheBudget: 8 * 1024 * 1024) }

    func draw(_ context: inout GraphicsContext, animation: String, time: Double,
              feet: CGPoint, height: CGFloat, left: Bool = false) {
        let pack = assets.pack
        guard let clip = pack.animation(animation) ?? pack.idleAnimation, !clip.frames.isEmpty else { return }
        let position = max(0, time) * clip.fps
        guard position.isFinite else { return }
        let index = Int(position.truncatingRemainder(dividingBy: Double(clip.frames.count)))
        guard let frame = assets.sourceImage(path: clip.frames[index]) else { return }
        let ratio = min(height / CGFloat(frame.height), height * 1.25 / CGFloat(frame.width))
        let width = ratio * CGFloat(frame.width)
        let drawHeight = ratio * CGFloat(frame.height)
        var layer = context
        layer.translateBy(x: feet.x.rounded(), y: feet.y.rounded())
        if left && pack.mirrorForFacing { layer.scaleBy(x: -1, y: 1) }
        let image = Image(decorative: frame, scale: 1).interpolation(.none)
        layer.draw(image, in: CGRect(x: -width / 2, y: -drawHeight, width: width, height: drawHeight))
    }
}
