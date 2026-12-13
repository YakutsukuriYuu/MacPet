import SwiftUI

final class TideFishing: ArcadeGame {
    enum Phase: Equatable { case waiting, bite, reeling, landed, missed, snapped, escaped }
    fileprivate enum Fish {
        case mint, coral, blue, gold
        var name: String {
            switch self {
            case .mint: return "薄荷鲷"
            case .coral: return "珊瑚鲤"
            case .blue: return "蓝鳍鲈"
            case .gold: return "金月鱼"
            }
        }
        var points: Int {
            switch self {
            case .mint: return 15
            case .coral: return 19
            case .blue: return 22
            case .gold: return 32
            }
        }
        var color: Color {
            switch self {
            case .mint: return ink(0x5cebc1)
            case .coral: return ink(0xff8971)
            case .blue: return ink(0x70caff)
            case .gold: return ink(0xffce44)
            }
        }
    }

    private(set) var score = 0
    private(set) var phase = Phase.waiting
    private(set) var tension = 0.0
    private(set) var progress = 0.0
    private(set) var catches = 0
    private var elapsed = 0.0
    private var age = 0.0
    private var down = false
    private(set) var easeOff = false
    private var slack = 0.0
    private var cast = 0
    private var fish = Fish.mint
    private var wait = 1.65
    private var spot = 466.0
    private var early = 0.0
    private var difficulty: Double { min(1, Double(catches) / 7) }
    private var window: Double { 1.65 - difficulty * 0.78 }
    private var surge: Double { (1 + sin(age * 5 + Double(cast))) / 2 }
    var finished: Bool { elapsed >= 55 }
    var status: String {
        if finished { return "收竿 · 共钓到\(catches)条" }
        switch phase {
        case .waiting: return down ? "松开，等浮漂下沉" : early > 0 ? "太早啦，再等等" : "等浮漂下沉"
        case .bite: return down ? "先松开，再按下提竿" : "咬钩了！按下提竿"
        case .reeling:
            if easeOff { return "松开降张力！" }
            if tension < 0.18 { return "快按住，鱼要跑了" }
            return down ? "收线中，红区松开" : "按住继续收线"
        case .landed: return "\(fish.name) +\(fish.points) 分"
        case .missed: return "错过了，再试一次"
        case .snapped: return "断线了，红区要松开"
        case .escaped: return "鱼跑了，及时按住"
        }
    }

    func input(_ event: ArcadeInput) {
        guard !finished else { return }
        switch event {
        case .press, .action:
            guard !down else { return }
            down = true
            if phase == .bite {
                transition(.reeling)
                tension = 0.28
            } else if phase == .waiting { early = 0.55 }
        case .release: down = false
        case .move: break
        }
    }

    func step(_ dt: Double) {
        guard dt.isFinite, dt > 0, !finished else { return }
        let end = min(55, elapsed + dt)
        // Bound integration steps so a dropped frame cannot skip a bite or a break.
        while elapsed < end {
            let next = min(end, elapsed + 1 / 120.0)
            let delta = next - elapsed
            elapsed = next
            age += delta
            early = max(0, early - delta)
            switch phase {
            case .waiting:
                if age >= wait { transition(.bite) }
            case .bite:
                if age >= window { transition(.missed) }
            case .reeling: reel(delta)
            case .landed, .missed, .snapped, .escaped:
                if age >= 1.05 {
                    cast += 1
                    spot = .random(in: 390...565)
                    wait = .random(in: 1.35...2.25)
                    // Keep the introductory fish until landed. Every fifth catch is rare.
                    if catches == 0 { fish = .mint }
                    else if catches % 5 == 4 { fish = .gold }
                    else { fish = [.mint, .blue, .coral][cast % 3] }
                    tension = 0
                    progress = 0
                    easeOff = false
                    slack = 0
                    transition(.waiting)
                }
            }
        }
    }

    private func transition(_ phase: Phase) {
        self.phase = phase
        age = 0
    }

    private func reel(_ dt: Double) {
        let strength = Double(fish.points - 15) / 17
        let pull = catches == 0 ? 0.30 : 0.42 + 0.2 * difficulty + 0.15 * strength + 0.26 * surge
        tension = min(1, max(0, tension + dt * (down ? pull : -0.84)))
        if tension >= 0.74 { easeOff = true }
        if tension <= 0.36 { easeOff = false }
        slack = tension < 0.08 ? slack + dt : 0
        let speed = catches == 0 ? 0.62 : 0.55 - 0.09 * difficulty - 0.07 * strength
        progress = min(1, max(0, progress + dt * (down ? speed : -0.045)))
        if tension >= 1 { transition(.snapped) }
        else if slack >= 0.85 { transition(.escaped) }
        else if progress >= 1 {
            score += fish.points
            catches += 1
            transition(.landed)
        }
    }
}

private func ink(_ rgb: Int) -> Color {
    Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
          blue: Double(rgb & 255) / 255)
}

private extension TideFishing {
    static let navy = ink(0x102e40)
    static let cream = ink(0xfff5ca)
    static let mint = ink(0x60efc4)
    static let gold = ink(0xffce44)
    static let red = ink(0xff6465)

    struct Painter {
        var canvas: GraphicsContext
        func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
            guard w > 0, h > 0 else { return }
            canvas.fill(Path(CGRect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())), with: .color(color))
        }
        func label(_ text: String, _ x: Double, _ y: Double, _ size: Double, _ color: Color = .white, anchor: UnitPoint = .center) {
            let title = Text(text).font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(color)
            canvas.draw(title, at: CGPoint(x: x, y: y), anchor: anchor)
        }
        func panel(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ edge: Color) {
            box(x + 4, y + 4, w - 8, h, .black.opacity(0.24))
            box(x + 4, y, w - 8, h, edge)
            box(x, y + 4, w, h - 8, edge)
            box(x + 5, y + 2, w - 10, h - 4, navy)
            box(x + 2, y + 5, w - 4, h - 10, navy)
        }
        func pier() {
            let dark = ink(0x472e35), wood = ink(0xb06340), light = ink(0xffc075)
            for x in [18.0, 115, 166] {
                box(x - 5, 258, 32, 5, navy.opacity(0.35))
                box(x, 205, 20, 57, dark)
                box(x + 3, 219, 13, 37, wood)
                box(x + 4, 219, 4, 34, light.opacity(0.55))
                for y in [225.0, 231] { box(x - 2, y, 24, 4, cream) }
                box(x - 7, 257, 17, 3, mint)
                box(x + 15, 262, 13, 2, .white.opacity(0.7))
            }
            box(0, 194, 198, 23, dark)
            box(0, 204, 195, 9, wood)
            for i in 0..<6 {
                let x = Double(i * 33)
                box(x, 191, 31, 11, dark)
                box(x, 193, 30, 8, light)
                box(x + 5, 196, 4, 3, wood)
                box(x + 13, 206, 4, 4, dark)
                box(x + 19, 208, 9, 2, dark.opacity(0.4))
            }
        }
        func sprite(_ fish: Fish, _ x: Double, _ y: Double, _ scale: Double, right: Bool = false) {
            let rows = [".....###......", "...##oo###...#", "..#oowoooo#.#o", ".#ooowooowo#oo", "#o#oowoowwoo##", "#owoowooooo#oo", ".#wwwwwwww#.#o", "..###oo###...#", ".....##......."]
            for (j, row) in rows.enumerated() {
                for (i, pixel) in row.enumerated() where pixel != "." {
                    let c = pixel == "#" ? navy : pixel == "w" ? cream : fish.color
                    let dx = Double(right ? 6 - i : i - 7)
                    box(x + scale * dx, y + scale * Double(j - 4), scale, scale, c)
                }
            }
        }
        func sparkle(_ x: Double, _ y: Double, _ color: Color) {
            box(x - 5, y - 1, 12, 3, color)
            box(x - 1, y - 5, 3, 12, color)
        }
    }
}

extension TideFishing {
    func draw(_ context: inout GraphicsContext, pet: ArcadePet) {
        var p = Painter(canvas: context)
        let t = elapsed
        let pulling = phase == .reeling
        let landed = phase == .landed
        let biting = phase == .bite
        let bob = sin(t * 4)
        let x = pulling ? spot - (spot - 251) * progress + 7 * sin(age * 9) : spot
        let y = 222 + (biting ? 15 + 4 * sin(age * 21) : 3 * bob)

        for i in 0..<3 {
            let drift = (t * (18 + Double(i * 7)) + Double(i * 271)).truncatingRemainder(dividingBy: 800)
            let fx = i == 1 ? 760 - drift : drift - 40
            let fy = 280 + Double(i * 28) + sin(t * 2 + Double(i)) * 5
            p.sprite([.blue, .coral, .mint][i], fx, fy, 2, right: i != 1)
            p.box(fx + (i == 1 ? -20 : 20), fy - 8 - 14 * abs(bob), 3, 3, .white.opacity(0.7))
        }
        p.pier()
        p.box(58, 188, 95, 7, Self.navy.opacity(0.32))
        pet.draw(&p.canvas, animation: landed ? "happy" : "idle", time: landed ? age : t, feet: CGPoint(x: 108, y: 194), height: 106, left: false)

        let tip = CGPoint(x: 251, y: 66 + (pulling ? 45 * tension : landed ? -22 : 3 * bob))
        var rod = Path()
        rod.move(to: CGPoint(x: 135, y: 164))
        rod.addQuadCurve(to: tip, control: CGPoint(x: 210, y: 49))
        p.canvas.stroke(rod, with: .color(Self.navy), lineWidth: 7)
        p.canvas.stroke(rod, with: .color(ink(0xffb460)), lineWidth: 3)
        p.box(145, 142, 14, 14, Self.navy)
        p.box(148, 145, 8, 8, Self.gold)
        p.box(247, tip.y - 4, 8, 8, Self.navy)

        if phase == .waiting || biting || pulling || landed {
            let lift = min(1, age * 2.5)
            let endX = landed ? 251 - 54 * lift : x
            let endY = landed ? 232 - 109 * lift - 38 * sin(.pi * lift) : y
            var line = Path()
            line.move(to: tip)
            line.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: (251 + endX) / 2, y: (tip.y + endY) / 2 + (pulling ? 3 : 32)))
            p.canvas.stroke(line, with: .color(Self.navy.opacity(0.68)), lineWidth: 3)
            p.canvas.stroke(line, with: .color(.white), lineWidth: 1.5)
            if landed {
                p.sprite(fish, endX, endY, 4)
                for i in 0..<6 {
                    let angle = Double(i) * .pi / 3 + age
                    p.sparkle(endX + 44 * cos(angle), endY + 32 * sin(angle), Self.gold)
                }
            } else {
                for i in 0..<2 {
                    let wave = (t * (pulling ? 2 : 1) + Double(i) / 2).truncatingRemainder(dividingBy: 1)
                    let radius = 12 + 42 * wave
                    let tint = Color.white.opacity(1 - wave)
                    for sign in [-1.0, 1] {
                        p.box(x + sign * radius - 7, 224, 14, 3, tint)
                        p.box(x - radius / 2, 224 + sign * radius / 5, radius, 2, tint)
                    }
                }
                let approach = phase == .waiting ? max(0, 1 - age / wait) : 0
                let fishX = x + 20 + approach * 153 + 3 * sin(t * 9)
                let fishY = y + 9 + approach * 50 + 4 * sin(t * 6)
                p.sprite(fish, fishX, fishY, fish == .gold ? 4 : 3)
                if fish == .gold { p.sparkle(fishX + 18, fishY - 21 + 4 * bob, Self.gold) }
                p.box(x - 6, y - 19, 12, 24, Self.navy)
                p.box(x - 4, y - 17, 8, 10, Self.red)
                p.box(x - 4, y - 7, 8, 9, .white)
                if biting || pulling {
                    for i in 0..<8 {
                        let f = (age * 2.8 + Double(i) / 8).truncatingRemainder(dividingBy: 1)
                        let dx = (i.isMultiple(of: 2) ? 1.0 : -1.0) * (14 + f * 43)
                        p.box(x + dx, 222 - sin(f * .pi) * Double(15 + 3 * i), 4, 5, .white.opacity(1 - f))
                    }
                }
                if biting {
                    p.panel(x - 71, 147, 142, 41, Self.gold)
                    p.label(down ? "松开再按！" : "咬钩！快按下", x, 165, 18, Self.gold)
                    p.box(x - 62, 179, 124 * max(0, 1 - age / window), 4, Self.gold)
                }
            }
        }
        drawPanel(p)
    }

    private func drawPanel(_ p: Painter) {
        let color = fish.color
        p.panel(394, 14, 310, 105, color)
        p.sprite(fish, 425, 39, 3)
        p.label(fish.name, 458, 38, 16, color, anchor: .leading)
        p.label("+\(fish.points)", 514, 38, 15, Self.cream, anchor: .leading)
        p.label("剩余 \(Int(ceil(55 - elapsed))) 秒", 687, 38, 16, .white, anchor: .trailing)
        if phase == .reeling {
            let danger = easeOff
            let cue = danger ? "松开！" : tension < 0.18 ? "按住！" : down ? "收线中" : "按住"
            p.label("收线", 425, 68, 14)
            p.box(453, 62, 165, 12, .black.opacity(0.5))
            p.box(453, 62, 165 * progress, 12, Self.mint)
            p.label("\(Int(progress * 100))%", 657, 68, 14, Self.mint)
            p.label("张力", 425, 95, 14)
            p.box(453, 89, 29, 12, ink(0x629edf))
            p.box(482, 89, 93, 12, Self.mint)
            p.box(575, 89, 43, 12, Self.red)
            let cursor = 453 + 165 * tension
            p.box(cursor - 4, 84, 8, 22, Self.navy)
            p.box(cursor - 2, 85, 4, 20, .white)
            p.label(cue, 657, 95, 16, danger ? Self.red : Self.cream)
        } else {
            p.box(410, 57, 278, 2, color.opacity(0.35))
            p.label(status, 549, 84, 19, phase == .landed || phase == .bite ? Self.gold : .white)
        }
    }
}
