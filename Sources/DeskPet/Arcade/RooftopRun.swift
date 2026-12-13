import SwiftUI

final class RooftopRun: ArcadeGame {
    enum Pattern { case bun, cactus, tower, twins }
    struct Wave {
        let time: Double
        let pattern: Pattern
        var stars = 0
        var hit = false
        var spread: Double { pattern == .twins ? 0.18 : 0 }
        var height: Double {
            switch pattern {
            case .bun, .twins: return 32
            case .cactus: return 48
            case .tower: return 96
            }
        }
        func starHeight(_ index: Int) -> Double {
            switch pattern {
            case .tower, .twins: return [120, 158, 148][index]
            default: return [62, 84, 62][index]
            }
        }
    }
    private struct Effect {
        enum Kind { case dust, spark, hurt, label(String) }
        let kind: Kind
        let x, y, start: Double
    }
    private static let runner = 142.0, floorY = 290.0, duration = 45.0
    // Absolute crossing times keep the jump windows predictable as the roofs accelerate.
    private static func distance(_ t: Double) -> Double { 262 * t + 1.5 * t * t }
    private(set) var waves: [Wave] = {
        var route: [Pattern] = [
            .bun, .cactus, .bun, .cactus, .tower, .bun, .tower,
            .cactus, .twins, .bun, .tower, .twins, .cactus, .bun,
            .twins, .tower, .cactus, .twins, .bun, .tower, .tower,
            .cactus, .twins, .tower, .bun, .twins, .cactus, .tower
        ]
        // Keep the introduction predictable, then vary the order within each difficulty band.
        for start in stride(from: 8, to: route.count, by: 5) {
            route[start..<min(start + 5, route.count)].shuffle()
        }
        return route.enumerated().map { i, pattern in
            let n = Double(i)
            return Wave(time: 1.52 + 1.92 * n - 0.013 * n * n, pattern: pattern)
        }
    }()
    private(set) var elapsed = 0.0
    private(set) var lives = 3
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var altitude = 0.0
    private(set) var jumps = 0
    private var velocity = 0.0
    private var lastHit = -10.0, lastLanding = -10.0
    private var effects = [Effect]()
    private var current = 0
    var finished: Bool { lives == 0 || elapsed >= Self.duration }
    var status: String {
        if finished { return lives == 0 ? "下次再冲！" : "抵达终点！" }
        if elapsed - lastHit < 0.7 { return "小心脚下！" }
        guard current < waves.count else { return "冲向终点！" }
        switch waves[current].pattern {
        case .tower: return "高高叠，跳两次"
        case .twins: return "双面包，空中再跳"
        default: return combo >= 3 ? "完美连击 ×\(combo)" : "跳起收集星星"
        }
    }

    func input(_ event: ArcadeInput) {
        guard !finished, jumps < 2 else { return }
        switch event {
        case .press, .action:
            jumps += 1
            velocity = 495
            emit(jumps == 1 ? .dust : .spark, Self.runner, Self.floorY - altitude)
        default: break
        }
    }

    private func emit(_ kind: Effect.Kind, _ x: Double, _ y: Double) {
        effects.append(Effect(kind: kind, x: x, y: y, start: elapsed))
    }

    func step(_ dt: Double) {
        guard dt.isFinite, dt > 0, !finished else { return }
        let target = min(Self.duration, elapsed + dt)
        while elapsed < target && lives > 0 {
            let next = min(target, elapsed + 1.0 / 120)
            let delta = next - elapsed
            elapsed = next
            if jumps > 0 {
                altitude += (velocity - 740 * delta) * delta
                velocity -= 1480 * delta
                if altitude <= 0 {
                    altitude = 0
                    jumps = 0
                    lastLanding = elapsed
                    emit(.dust, Self.runner, Self.floorY)
                }
            }
            checkWave()
        }
        effects.removeAll { elapsed - $0.start > 0.6 }
    }

    private func checkWave() {
        guard current < waves.count else { return }
        let wave = waves[current]
        let scroll = Self.distance(elapsed)
        if !wave.hit {
            let near = Self.distance(wave.time - wave.spread) - scroll
            let far = Self.distance(wave.time + wave.spread) - scroll
            if min(abs(near), abs(far)) < 31 && altitude < wave.height - 4 {
                waves[current].hit = true
                lives -= 1
                combo = 0
                lastHit = elapsed
                emit(.hurt, Self.runner, Self.floorY - altitude - 30)
                return
            }
            for i in 0..<3 where wave.stars & (1 << i) == 0 {
                let dx = Self.distance(wave.time + Double(i - 1) * 0.16) - scroll
                let height = wave.starHeight(i)
                if abs(dx) < 25 && abs(altitude - height) < 34 {
                    waves[current].stars |= 1 << i
                    score += 1
                    emit(.spark, Self.runner + dx, Self.floorY - 32 - height)
                }
            }
        }
        if scroll > Self.distance(wave.time + max(0.16, wave.spread)) + 31 {
            if !wave.hit {
                combo = waves[current].stars == 7 ? combo + 1 : 0
                let bonus = combo >= 3 ? 5 : 3
                score += bonus
                let label = combo >= 3 ? "连击 ×\(combo)  +5" : "+3"
                emit(.label(label), Self.runner + 26, max(84, Self.floorY - altitude - 82))
            }
            current += 1
        }
    }
}

private enum RoofArt {
    static let ink = Color(red: 0.21, green: 0.14, blue: 0.30)
    static let plum = Color(red: 0.37, green: 0.23, blue: 0.42)
    static let tile = Color(red: 0.54, green: 0.32, blue: 0.52)
    static let rose = Color(red: 0.89, green: 0.46, blue: 0.54)
    static let cream = Color(red: 1, green: 0.95, blue: 0.77)
    static let gold = Color(red: 1, green: 0.78, blue: 0.20)
    static let coral = Color(red: 1, green: 0.32, blue: 0.47)
    static let mint = Color(red: 0.44, green: 0.88, blue: 0.75)
    static let palette: [Character: Color] = [
        "#": ink, "w": cream, "y": gold, "p": coral, "m": mint,
        "g": Color(red: 0.18, green: 0.64, blue: 0.58),
        "o": Color(red: 0.97, green: 0.56, blue: 0.30), "r": rose
    ]
    struct Sprite {
        let layers: [(Color, Path)]
        init(_ rows: [String]) {
            var paths = [Character: Path]()
            for (y, row) in rows.enumerated() {
                for (x, c) in row.enumerated() where c != "." {
                    paths[c, default: Path()].addRect(CGRect(x: Double(x) - Double(row.count) / 2,
                                                             y: Double(y - rows.count), width: 1, height: 1))
                }
            }
            layers = paths.compactMap { key, path in RoofArt.palette[key].map { ($0, path) } }
        }
        func draw(_ context: GraphicsContext, _ x: Double, _ y: Double, _ scale: Double) {
            var copy = context
            copy.translateBy(x: x.rounded(), y: y.rounded())
            copy.scaleBy(x: scale, y: scale)
            for (color, path) in layers {
                copy.fill(path, with: .color(color), style: FillStyle(antialiased: false))
            }
        }
    }
    static let heart = Sprite([
        ".###..###.", "#ppp##ppp#", "#pwpppppp#", "#pppppppp#",
        ".#pppppp#.", "..#pprr#..", "...#rr#...", "....##...."
    ])
    static let star = Sprite([
        ".....#.....", "....#w#....", "....#w#....", "####wyy####", "#wwwyyyyyy#",
        ".#yyyyyyo#.", "..#yyyyo#..", "..#yyoyo#..", ".#yo###yo#.", ".##.....##."
    ])
    static let bun = Sprite([
        "...######...", "..#wwwwww#..", ".#woyyoyyw#.", "#wyyyyyyyyy#",
        "#yy#yyyy#yy#", "#ypyy##yypy#", ".#oooooooo#.", "..########.."
    ])
    static let mochi = Sprite([
        "....####....", "..##wwww##..", ".#wwwwwwww#.", "#wwwwwwwwww#",
        "#ww#wwww#ww#", "#wpww##wwpw#", ".#rrrrrrrr#.", "..########.."
    ])
    static let cactus = Sprite([
        "....#p#...", "...#pyp#..", "...####...", "..#wmmm#..", ".##mmmm###",
        "#mm#m#m#m#", "#gmpmmpmg#", ".##gmmg##.", ".########.", ".#oyyyyo#.", "..#roor#..", "..######.."
    ])
    static func rect(_ context: GraphicsContext, _ x: Double, _ y: Double,
                     _ w: Double, _ h: Double, _ color: Color) {
        context.fill(Path(CGRect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())),
                     with: .color(color))
    }
    static func roofs(_ c: GraphicsContext, _ distance: Double) {
        // A slower row of gables and glowing attic windows behind the running surface.
        for i in 0...6 {
            let x = Double(i * 144) - (distance * 0.42).truncatingRemainder(dividingBy: 144)
            rect(c, x + 98, 246, 14, 32, tile)
            rect(c, x + 95, 244, 20, 5, rose)
            for j in 0..<7 {
                let inset = Double(j * 9)
                rect(c, x + inset, 273 - Double(j * 5), 144 - 2 * inset, 5, rose)
                rect(c, x + inset, 275 - Double(j * 5), 144 - 2 * inset, 4, tile)
            }
            rect(c, x, 278, 144, 14, plum)
            for j in 0..<4 { rect(c, x + 48 + Double(j * 13), 281, 9, 8, cream) }
        }
        rect(c, 0, 290, 720, 70, ink)
        for row in 0..<3 {
            let y = 294 + Double(row * 20)
            let offset = (distance + Double(row % 2 * 18)).truncatingRemainder(dividingBy: 36)
            for i in 0...20 {
                let x = Double(i * 36) - offset
                rect(c, x, y, 34, 15, plum)
                rect(c, x + 3, y + 2, 28, 15, tile)
                rect(c, x + 6, y + 14, 22, 5, plum)
                rect(c, x + 4, y + 2, 5, 12, rose)
            }
        }
        rect(c, 0, 290, 720, 4, cream)
        rect(c, 0, 294, 720, 3, rose)
        rect(c, 0, 316, 720, 44, ink.opacity(0.26))
        rect(c, 0, 336, 720, 24, ink.opacity(0.42))
    }
}

extension RooftopRun {
    private typealias Art = RoofArt

    func draw(_ context: inout GraphicsContext, pet: ArcadePet) {
        let scroll = Self.distance(elapsed)
        Art.roofs(context, scroll)
        for wave in waves {
            let x = Self.runner + Self.distance(wave.time) - scroll
            if x > 850 { break }
            if x < -120 { continue }
            drawWave(wave, context, scroll)
        }
        let finishX = Self.runner + Self.distance(Self.duration) - scroll
        if finishX < 740 {
            Art.rect(context, finishX, 155, 5, 135, Art.ink)
            for i in 0..<6 {
                for j in 0..<4 {
                    Art.rect(context, finishX + 5 + Double(i * 9), 155 + Double(j * 9), 9, 9,
                             (i + j).isMultiple(of: 2) ? Art.cream : Art.ink)
                }
            }
        }
        let shadow = 58 - altitude * 0.19
        Art.rect(context, Self.runner - shadow / 2, 288, shadow, 6, Art.ink.opacity(0.5))
        var runner = context
        if elapsed - lastHit < 0.65 && Int(elapsed * 12).isMultiple(of: 2) { runner.opacity = 0.46 }
        let feet = CGPoint(x: Self.runner, y: Self.floorY - altitude)
        let squash = max(0, 1 - (elapsed - lastLanding) * 9)
        pet.draw(&runner, animation: "walk", time: elapsed * 1.4, feet: feet, height: 66 - 6 * squash, left: false)
        if jumps == 1 {
            for i in 0..<3 {
                Art.rect(context, Self.runner - 42 - Double(i * 4), feet.y - 25 + Double(i * 4),
                         Double(6 + i * 4), 3, Art.cream)
            }
        }
        drawEffects(context)
        for i in 0..<3 {
            var heart = context
            if i >= lives { heart.opacity = 0.27 }
            Art.heart.draw(heart, 30 + Double(i * 36), 41, 3)
        }
        Art.rect(context, 180, 23, 360, 12, Art.ink)
        Art.rect(context, 183, 26, 354, 6, Art.plum)
        let progress = 354 * elapsed / Self.duration
        Art.rect(context, 183, 26, progress, 6, Art.mint)
        Art.star.draw(context, 183 + progress, 39, 2)
        caption("\(Int(ceil(Self.duration - elapsed))) 秒", context, 663, 29)
    }

    private func drawWave(_ wave: Wave, _ context: GraphicsContext, _ scroll: Double) {
        var c = context
        if wave.hit { c.opacity = 0.48 }
        let x = Self.runner + Self.distance(wave.time) - scroll
        switch wave.pattern {
        case .bun: Art.bun.draw(c, x, Self.floorY, 4)
        case .cactus: Art.cactus.draw(c, x, Self.floorY, 4)
        case .tower:
            Art.bun.draw(c, x, Self.floorY, 4)
            Art.mochi.draw(c, x + 2 * sin(elapsed * 6), Self.floorY - 32, 4)
            Art.bun.draw(c, x + 4 * sin(elapsed * 6), Self.floorY - 64, 4)
        case .twins:
            Art.bun.draw(c, Self.runner + Self.distance(wave.time - wave.spread) - scroll, Self.floorY, 4)
            Art.bun.draw(c, Self.runner + Self.distance(wave.time + wave.spread) - scroll, Self.floorY, 4)
        }
        for i in 0..<3 where wave.stars & (1 << i) == 0 {
            let sx = Self.runner + Self.distance(wave.time + Double(i - 1) * 0.16) - scroll
            let sy = Self.floorY - wave.starHeight(i) - 32 + 3 * sin(elapsed * 6 + Double(i))
            Art.star.draw(c, sx, sy + 10, 2)
            if sin(sx / 26) > 0.3 {
                Art.rect(c, sx + 10, sy - 14, 8, 2, .white)
                Art.rect(c, sx + 13, sy - 17, 2, 8, .white)
            }
        }
    }

    private func caption(_ text: String, _ c: GraphicsContext, _ x: Double, _ y: Double) {
        let label = Text(text).font(.system(size: 17, weight: .heavy, design: .rounded))
        c.draw(label.foregroundColor(Art.ink), at: CGPoint(x: x + 1, y: y + 2))
        c.draw(label.foregroundColor(Art.cream), at: CGPoint(x: x, y: y))
    }

    private func drawEffects(_ context: GraphicsContext) {
        for effect in effects {
            var c = context
            let t = (elapsed - effect.start) / 0.6
            c.opacity = min(1, 2 * (1 - t))
            switch effect.kind {
            case .label(let label): caption(label, c, effect.x, effect.y - 28 * t)
            case .dust:
                for i in 0..<4 {
                    let x = effect.x - 15 - t * Double(52 + 22 * i)
                    Art.rect(c, x, effect.y - 5 - sin(t * .pi) * Double(6 + 4 * i), 10 - t * 8, 5, Art.cream)
                }
            case .spark, .hurt:
                var color = Art.gold
                if case .hurt = effect.kind { color = Art.coral }
                for i in 0..<8 {
                    let angle = Double(i) * .pi / 4
                    let radius = 8 + 42 * t
                    Art.rect(c, effect.x + cos(angle) * radius - 35 * t, effect.y + sin(angle) * radius,
                             6 - t * 4, 6 - t * 4, i.isMultiple(of: 2) ? color : Art.cream)
                }
            }
        }
    }
}
