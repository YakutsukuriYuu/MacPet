import SwiftUI

final class StarTrail: ArcadeGame {
    // Ports run clockwise from north. Each route lists the corners of a solved wire.
    struct Board {
        let columns: Int, rows: Int, pitch: Int
        let source: Int
        let lamps: [Int]
        let solution: [Int]
        let order: [Int]
        let budget: Int
        private(set) var tiles: [Int]
        private(set) var powered = Set<Int>()
        private(set) var lit = Set<Int>()
        private(set) var moves = 0

        var solved: Bool { lit.count == lamps.count }
        var hint: Int? { order.first { tiles[$0] != solution[$0] } }
        var origin: CGPoint { CGPoint(x: 360 - columns * pitch / 2, y: 180 - rows * pitch / 2) }
        func center(_ index: Int) -> CGPoint {
            CGPoint(x: Int(origin.x) + (index % columns) * pitch + pitch / 2,
                    y: Int(origin.y) + (index / columns) * pitch + pitch / 2)
        }
        func tile(at point: CGPoint) -> Int? {
            let x = point.x - origin.x, y = point.y - origin.y
            guard x >= 0, y >= 0, x < CGFloat(columns * pitch), y < CGFloat(rows * pitch) else { return nil }
            let index = Int(y) / pitch * columns + Int(x) / pitch
            return tiles[index] == 0 ? nil : index
        }

        init<R: RandomNumberGenerator>(level: Int, using rng: inout R) {
            let routes: [[Int]] // Decimal row, column pairs, starting at 00.
            switch level {
            case 0:
                (columns, rows, pitch) = (5, 3, 72)
                routes = [[10, 12, 2, 4]]
            case 1:
                (columns, rows, pitch) = (6, 4, 64)
                let turn = Int.random(in: 1...2, using: &rng)
                routes = [[20, 20 + turn, turn, 4, 34, 35]]
            case 2:
                (columns, rows, pitch) = (6, 4, 64)
                let fork = Int.random(in: 2...4, using: &rng)
                routes = [[10, 10 + fork, fork, 5], [10 + fork, 30 + fork, 35]]
            case 3:
                (columns, rows, pitch) = (7, 5, 56)
                let fork = Int.random(in: 4...5, using: &rng)
                routes = [[30, 31, 11, 10 + fork, fork, 6], [10 + fork, 40 + fork, 46]]
            default:
                (columns, rows, pitch) = (7, 5, 56)
                let fork = Int.random(in: 1...2, using: &rng)
                let branch = Int.random(in: 4...5, using: &rng)
                routes = [[20, 20 + fork, fork, 6], [20 + fork, 40 + fork, 46], [branch, 20 + branch, 26]]
            }
            let flip = level > 0 && Bool.random(using: &rng)
            let width = columns, height = rows
            func index(_ point: Int) -> Int {
                (flip ? height - 1 - point / 10 : point / 10) * width + point % 10
            }
            source = index(routes[0][0])
            lamps = routes.map { index($0.last!) }
            var wires = Array(repeating: 0, count: width * height)
            wires[source] = 8
            var sequence = [source]
            for route in routes {
                var tile = index(route[0])
                for target in route.dropFirst().map(index) {
                    let stride = (target - tile).signum() * (tile / width == target / width ? 1 : width)
                    let port = stride == 1 ? 2 : stride == -1 ? 8 : stride > 0 ? 4 : 1
                    while tile != target {
                        wires[tile] |= port
                        tile += stride
                        wires[tile] |= Self.opposite(port)
                        sequence.append(tile)
                    }
                }
            }
            for lamp in lamps { wires[lamp] |= 2 }
            order = sequence
            solution = wires
            // Scramble backwards so the clockwise cost is known even for straight tiles.
            let required = Set(sequence.shuffled(using: &rng).prefix(level + 2))
            var cost = 0
            for tile in sequence {
                let turns: Int
                if level == 0 {
                    turns = tile == 6 || tile == 2 ? 1 : 0
                } else {
                    let limit = wires[tile] == 5 || wires[tile] == 10 ? 1 : min(3, level + 1)
                    turns = Int.random(in: (required.contains(tile) ? 1 : 0)...limit, using: &rng)
                }
                for _ in 0..<turns { wires[tile] = (wires[tile] >> 1) | ((wires[tile] & 1) << 3) }
                cost += turns
            }
            budget = cost
            tiles = wires
            trace()
        }

        private static func opposite(_ port: Int) -> Int { port < 4 ? port << 2 : port >> 2 }

        private mutating func trace() {
            powered.removeAll(keepingCapacity: true)
            lit.removeAll(keepingCapacity: true)
            guard tiles[source] & 8 != 0 else { return }
            var stack = [source]
            powered.insert(source)
            while let tile = stack.popLast() {
                for (port, delta) in [(1, -columns), (2, 1), (4, columns), (8, -1)] where tiles[tile] & port != 0 {
                    let next = tile + delta
                    guard tiles.indices.contains(next),
                          abs(delta) != 1 || next / columns == tile / columns,
                          tiles[next] & Self.opposite(port) != 0,
                          powered.insert(next).inserted else { continue }
                    stack.append(next)
                }
            }
            for lamp in lamps where powered.contains(lamp) && tiles[lamp] & 2 != 0 { lit.insert(lamp) }
        }

        mutating func rotate(_ tile: Int) {
            guard !solved, tiles.indices.contains(tile), tiles[tile] != 0 else { return }
            tiles[tile] = (tiles[tile] << 1) & 15 | (tiles[tile] >> 3)
            moves += 1
            trace()
        }
    }

    private(set) var level = 0
    private(set) var score = 0
    private(set) var finished = false
    private(set) var board: Board
    private var elapsed = 0.0
    private var celebration = 0.0
    private var hover: Int?
    private var hinted: Int?
    private var turned: Int?
    private var turnTime = 0.0

    init() {
        var rng = SystemRandomNumberGenerator()
        board = Board(level: 0, using: &rng)
    }

    var status: String {
        if finished { return "五段星径全部点亮" }
        if board.solved { return "第\(level + 1)关 · 星灯点亮啦" }
        if level == 0 || hinted != nil { return "点击金框转动小径" }
        return "第\(level + 1)关 · 星灯 \(board.lit.count)/\(board.lamps.count)"
    }

    func step(_ dt: Double) {
        guard !finished, dt.isFinite, dt > 0 else { return }
        elapsed += dt
        guard board.solved else { return }
        celebration += dt
        guard celebration >= 1.35 else { return }
        if level == 4 { finished = true; return }
        level += 1
        var rng = SystemRandomNumberGenerator()
        board = Board(level: level, using: &rng)
        celebration = 0
        turned = nil
        hover = nil
    }

    func input(_ event: ArcadeInput) {
        guard !finished, !board.solved else { return }
        switch event {
        case .move(let point): hover = board.tile(at: point)
        case .action: hinted = board.hint
        case .press(let point):
            guard let tile = board.tile(at: point) else { return }
            board.rotate(tile)
            turned = tile
            turnTime = elapsed
            hover = tile
            hinted = nil
            if board.solved { score += max(20, 40 - 2 * max(0, board.moves - board.budget)) }
        case .release: break
        }
    }

    func draw(_ context: inout GraphicsContext, pet: ArcadePet) {
        var art = TrailArt(context: context, time: elapsed)
        let half = CGFloat(board.pitch / 2)
        let source = board.center(board.source)
        let feet = CGPoint(x: 76, y: 288)
        art.island(feet)
        pet.draw(&art.context, animation: board.solved ? "happy" : "idle", time: board.solved ? celebration : elapsed, feet: feet, height: 112, left: false)
        let x = board.origin.x, y = board.origin.y
        let w = 720 - x * 2, h = 360 - y * 2
        art.frame(x, y, w, h)
        let battery = CGPoint(x: x - 42, y: source.y)
        art.wire(battery.x, source.y, 42, true)
        art.beacon(battery, lit: true, source: true)
        for tile in board.lamps {
            let p = board.center(tile), lit = board.lit.contains(tile)
            let lamp = CGPoint(x: p.x + half + 58, y: p.y)
            art.wire(p.x + half, p.y, 58, lit)
            art.beacon(lamp, lit: lit, source: false)
            if lit && board.solved { art.burst(lamp, age: celebration) }
        }
        let hint = level == 0 ? board.hint : hinted
        for tile in board.tiles.indices {
            let center = board.center(tile)
            art.tile(center, half: half, ports: board.tiles[tile], lit: board.powered.contains(tile),
                     hover: hover == tile && !board.solved, hint: hint == tile,
                     turn: turned == tile ? max(0, 1 - (elapsed - turnTime) / 0.16) : 0)
        }
    }
}

private struct TrailArt {
    var context: GraphicsContext
    let time: Double
    private let ink = Color(red: 0.055, green: 0.065, blue: 0.17)
    private let trim = Color(red: 0.49, green: 0.53, blue: 0.8)
    private let gold = Color(red: 1, green: 0.72, blue: 0.23)
    private let light = Color(red: 1, green: 0.98, blue: 0.71)
    private let cold = Color(red: 0.57, green: 0.74, blue: 0.89)
    private var pulse: Double { 0.5 + 0.5 * sin(time * 4) }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color, cut: CGFloat = 0) {
        let rect = CGRect(x: x, y: y, width: w, height: h)
        var path = Path()
        if cut == 0 { path.addRect(rect) }
        else {
            path.addRect(rect.insetBy(dx: cut, dy: 0))
            path.addRect(rect.insetBy(dx: 0, dy: cut))
        }
        context.fill(path, with: .color(color))
    }

    func halo(_ p: CGPoint, radius: CGFloat, color: Color) {
        let rect = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(rect), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                                       center: p, startRadius: 0, endRadius: radius))
    }

    func sparkle(_ p: CGPoint, _ r: CGFloat, _ color: Color) {
        box(p.x - 1, p.y - r, 2, 2 * r, color)
        box(p.x - r, p.y - 1, 2 * r, 2, color)
        box(p.x - 2, p.y - 2, 4, 4, color)
    }

    func island(_ feet: CGPoint) {
        let x = feet.x, y = feet.y
        box(x - 62, y - 3, 124, 18, ink, cut: 5)
        box(x - 48, y + 12, 96, 11, ink, cut: 4)
        box(x - 31, y + 21, 54, 10, ink, cut: 4)
        box(x - 58, y + 1, 116, 9, trim.opacity(0.45), cut: 3)
        box(x - 60, y - 5, 120, 10, Color(red: 0.27, green: 0.69, blue: 0.67), cut: 3)
        box(x - 53, y - 5, 106, 3, .mint)
        box(x - 31, y - 3, 62, 6, ink.opacity(0.65), cut: 3)
        for i in [-51, -43, 42, 51] {
            let dx = CGFloat(i), dy: CGFloat = abs(i) == 51 ? 13 : 8
            box(x + dx, y - dy, 3, dy, .mint)
            sparkle(CGPoint(x: x + dx + 1, y: y - dy), 4, light)
        }
    }

    func frame(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        box(x - 12, y - 10, w + 24, h + 26, ink, cut: 8)
        box(x - 10, y - 9, w + 20, h + 20, trim, cut: 7)
        box(x - 8, y - 6, w + 16, h + 15, Color(red: 0.22, green: 0.23, blue: 0.45), cut: 5)
        box(x - 3, y - 3, w + 6, h + 6, ink)
        for a in [x - 5, x + w + 5] {
            for b in [y - 4, y + h + 5] { sparkle(CGPoint(x: a, y: b), 5, gold) }
        }
    }

    func wire(_ x: CGFloat, _ y: CGFloat, _ length: CGFloat, _ lit: Bool) {
        box(x, y - 9, length, 18, ink)
        box(x, y - 6, length, 12, lit ? gold : trim)
        box(x, y - 2, length, 4, lit ? light : cold)
        if lit { sparkle(CGPoint(x: x + (time * 35).truncatingRemainder(dividingBy: length).rounded(), y: y), 5, .white) }
    }

    func beacon(_ p: CGPoint, lit: Bool, source: Bool) {
        let x = p.x, y = p.y, r: CGFloat = source ? 21 : 27
        let rim = lit ? gold : trim
        halo(p, radius: 65, color: lit ? gold.opacity(0.45 + pulse * 0.2) : cold.opacity(0.18))
        box(x - r, y - r, r*2, r*2, ink, cut: 8)
        box(x - r + 3, y - r + 3, r*2 - 6, r*2 - 6, rim, cut: 7)
        box(x - r + 6, y - r + 6, r*2 - 12, r*2 - 12, ink, cut: 5)
        if source {
            for (i, dx) in [0, -2, -4, -6, -8, 0, -2, -4, -6].enumerated() {
                box(x + CGFloat(dx), y - 13 + CGFloat(i * 3), i == 4 ? 17 : 7, 3, light)
            }
        } else {
            for (i, width) in [1, 3, 3, 11, 9, 7, 7, 7, 9, 3].enumerated() {
                let yy = y - 15 + CGFloat(i * 3)
                if i == 9 { box(x - 12, yy, 6, 3, rim); box(x + 6, yy, 6, 3, rim) }
                else {
                    let half = CGFloat(width) * 1.5
                    box(x - half, yy, half * 2, 3, lit ? (i < 6 ? light : gold) : cold)
                    if i >= 7 { box(x - CGFloat(i - 6), yy, CGFloat((i - 6) * 2), 3, ink) }
                }
            }
        }
        if lit {
            halo(p, radius: 34, color: gold.opacity(0.32))
            sparkle(CGPoint(x: x + r - 3, y: y - r + 1), 5 + (pulse * 4).rounded(), light)
        }
    }

    func tile(_ p: CGPoint, half: CGFloat, ports: Int, lit: Bool, hover: Bool, hint: Bool, turn: Double) {
        let x = p.x - half, y = p.y - half, size = half * 2
        if ports == 0 {
            box(x + 2, y + 2, size - 4, size - 4, trim.opacity(0.10), cut: 4)
            let phase = sin(p.x * 3 + p.y)
            sparkle(p, phase > 0 ? 6 : 3, trim.opacity(0.42))
            box(p.x + 10, p.y - 9, 3, 3, cold.opacity(0.25))
            box(p.x - 12, p.y + 6, 2, 2, trim.opacity(0.5))
            return
        }
        box(x + 1, y + 1, size - 2, size - 2, hover ? cold : trim.opacity(0.65), cut: 4)
        box(x + 2, y + 4, size - 4, size - 5, Color(red: 0.14, green: 0.16, blue: 0.34), cut: 4)
        box(x + 2, y + 4, size - 4, size - 9, (hover ? cold : trim).opacity(hover ? 0.38 : 0.23), cut: 4)
        if lit { halo(p, radius: half + 5, color: gold.opacity(0.38)) }
        var local = self
        local.context.translateBy(x: p.x, y: p.y)
        if turn > 0 { local.context.rotate(by: .degrees(-90 * turn * turn)) }
        for (radius, color) in [(CGFloat(10), ink), (7, lit ? gold : trim), (3, lit ? light : cold)] {
            let reach = half + radius
            if ports & 1 != 0 { local.box(-radius, -half, radius * 2, reach, color) }
            if ports & 2 != 0 { local.box(-radius, -radius, reach, radius * 2, color) }
            if ports & 4 != 0 { local.box(-radius, -radius, radius * 2, reach, color) }
            if ports & 8 != 0 { local.box(-half, -radius, reach, radius * 2, color) }
        }
        if lit { sparkle(p, 7 + (pulse * 3).rounded(), .white) }
        if hint || hover {
            let color = hint ? gold : Color.white.opacity(0.8)
            let inset: CGFloat = hint && pulse > 0.5 ? 3 : 5
            for a in [x + inset, x + size - inset - 4] {
                for b in [y + inset, y + size - inset - 4] {
                    box(a < p.x ? a : a - 9, b, 13, 4, color)
                    box(a, b < p.y ? b : b - 9, 4, 13, color)
                }
            }
        }
    }

    func burst(_ p: CGPoint, age: Double) {
        for i in 0..<12 {
            let a = Double(i) * .pi / 6
            let radius = 28 + age * (i.isMultiple(of: 2) ? 50 : 75)
            let point = CGPoint(x: p.x + cos(a) * radius, y: p.y + sin(a) * radius - age * 18)
            sparkle(point, 5, (i.isMultiple(of: 2) ? gold : light).opacity(max(0, 1 - age)))
        }
    }
}
