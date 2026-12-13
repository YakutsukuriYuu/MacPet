import CoreGraphics
import Foundation
import ImageIO

// MARK: - Manifest

/// `pet.json` — the complete description of a pet. Frames live next to it.
struct PetManifest: Codable {
    let formatVersion: Int
    let id: String
    let name: String
    let author: String?
    let description: String?
    let canvas: CanvasSpec
    let rendering: RenderingSpec?
    let animations: [String: AnimationSpec]
    let idleActions: [IdleActionSpec]?
    let anchors: AnchorsSpec?
    let behavior: BehaviorSpec?
    let effects: EffectsSpec?
    let shadow: ShadowSpec?
    let speech: SpeechSpec?
    let games: GamesSpec?

    struct GamesSpec: Codable {
        let catchSnacks: CatchSnacksSpec?
    }

    struct CatchSnacksSpec: Codable {
        let snackImage: String?
        let bonusImage: String?
        let catchAnimation: String?
        let finishLines: [String]?
    }

    struct CanvasSpec: Codable {
        let width: Int
        let height: Int
    }

    struct RenderingSpec: Codable {
        let defaultScale: Int?
        let presets: [Int]?
        let mirrorForFacing: Bool?
        let squashStretch: Bool?
        let proceduralMotion: Bool?
    }

    struct IdleActionSpec: Codable {
        let animation: String
        let weight: Double?
        let cooldown: Double?
        let beforeSleep: Bool?
    }

    struct AnimationSpec: Codable {
        let frames: [String]
        let fps: Double
        let loop: Bool?
        let stridePixels: Double?
    }

    struct RangeSpec: Codable {
        let min: Double
        let max: Double

        func sample() -> Double {
            let low = Swift.min(min, max)
            let high = Swift.max(min, max)
            guard low < high else { return Swift.max(0, low) }
            return Double.random(in: low...high)
        }
    }

    struct AnchorsSpec: Codable {
        let head: [Double]?
        let zzz: [Double]?
        let sweat: [Double]?
        let speech: [Double]?
    }

    struct SpeechSpec: Codable {
        let enabled: Bool?
        let every: RangeSpec?
        let duration: Double?
        let maxWidth: Double?
        let lines: Lines?
        let bubble: Bubble?

        struct Lines: Codable {
            let idle: [String]?
            let walk: [String]?
            let click: [String]?
            let drag: [String]?
        }

        struct Bubble: Codable {
            let background: String?
            let text: String?
            let border: String?
        }
    }

    struct BehaviorSpec: Codable {
        let walkSpeed: Double?
        let walkDuration: RangeSpec?
        let idleDelay: RangeSpec?
        let sleepAfter: Double?
        let autoSleep: Bool?
        let happyDuration: Double?
        let jumpVelocity: Double?
        let gravity: Double?
        let blinkEvery: RangeSpec?
        let blinkDuration: Double?
        let idleActionsEnabled: Bool?
        let idleActionEvery: RangeSpec?
    }

    struct EffectSpec: Codable {
        let enabled: Bool?
        let tint: String?
    }

    struct EffectsSpec: Codable {
        let hearts: EffectSpec?
        let zzz: EffectSpec?
        let dust: EffectSpec?
        let sweat: EffectSpec?
        let exclaim: EffectSpec?
        let sparkles: EffectSpec?
    }

    struct ShadowSpec: Codable {
        let enabled: Bool?
        let width: Double?
        let height: Double?
        let opacity: Double?
    }
}

// MARK: - Resolved values

struct RGBColor: Equatable {
    let r: UInt8
    let g: UInt8
    let b: UInt8

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.r = UInt8((value >> 16) & 0xFF)
        self.g = UInt8((value >> 8) & 0xFF)
        self.b = UInt8(value & 0xFF)
    }
}

struct NormalizedPoint {
    var x: CGFloat
    var y: CGFloat
}

struct ResolvedAnchors {
    var head = NormalizedPoint(x: 0.5, y: 0.75)
    var zzz = NormalizedPoint(x: 0.68, y: 0.67)
    var sweat = NormalizedPoint(x: 0.78, y: 0.53)
    var speech = NormalizedPoint(x: 0.5, y: 0.96)
}

struct SpeechBubbleStyle {
    var background = RGBColor(r: 255, g: 246, b: 224)
    var text = RGBColor(r: 58, g: 42, b: 36)
    var border = RGBColor(r: 58, g: 42, b: 36)
}

struct ResolvedSpeech {
    var enabled = false
    var every: ClosedRange<Double> = 60...150
    var duration: Double = 4.0
    var maxWidth: CGFloat = 220
    var lines: [String: [String]] = [:]
    var bubble = SpeechBubbleStyle()

    var isEmpty: Bool { lines.values.allSatisfy { $0.isEmpty } }

    func lines(for category: String) -> [String] {
        if let values = lines[category], !values.isEmpty { return values }
        return lines["idle"] ?? []
    }

    func categoryLines(_ category: String) -> [String] {
        lines[category] ?? []
    }
}

struct ResolvedBehavior {
    var walkSpeed: CGFloat = 55
    var walkDuration: ClosedRange<Double> = 1.4...3.4
    var idleDelay: ClosedRange<Double> = 2.0...4.5
    var sleepAfter: Double? = 90
    var happyDuration: Double = 0.95
    var jumpVelocity: CGFloat = 560
    var gravity: CGFloat = 2200
    var blinkEvery: ClosedRange<Double> = 2.5...6.5
    var blinkDuration: Double = 0.14
    var idleActionsEnabled = true
    var idleActionEvery: ClosedRange<Double> = 8...16
}

struct ResolvedEffect {
    var enabled: Bool = true
    var tint: RGBColor?
}

struct ResolvedEffects {
    var hearts = ResolvedEffect(tint: RGBColor(r: 229, g: 82, b: 110))
    var zzz = ResolvedEffect(tint: RGBColor(r: 255, g: 235, b: 205))
    var dust = ResolvedEffect(tint: RGBColor(r: 172, g: 150, b: 128))
    var sweat = ResolvedEffect(tint: nil)
    var exclaim = ResolvedEffect(tint: RGBColor(r: 255, g: 196, b: 84))
    var sparkles = ResolvedEffect(tint: RGBColor(r: 255, g: 226, b: 140))
}

struct ResolvedCatchSnacks {
    var snackImageURL: URL?
    var bonusImageURL: URL?
    var catchAnimation = "happy"
    var finishLines: [String] = []
}

struct ResolvedShadow {
    var enabled: Bool = true
    var width: Double = 20
    var height: Double = 4
    var opacity: Double = 0.62
}

// MARK: - Validation

struct PetIssue: CustomStringConvertible {
    enum Severity: String {
        case error
        case warning
    }

    let severity: Severity
    let message: String

    var description: String { "[\(severity.rawValue)] \(message)" }
}

struct PetPackLoadError: LocalizedError {
    let issues: [PetIssue]

    var errorDescription: String? {
        issues.filter { $0.severity == .error }.map(\.message).joined(separator: "\n")
    }
}

// MARK: - PetPack

struct PetPack {
    let url: URL
    let manifest: PetManifest

    var id: String { manifest.id }
    var displayName: String { manifest.name }
    var canvasWidth: Int { manifest.canvas.width }
    var canvasHeight: Int { manifest.canvas.height }

    var idleAnimation: PetManifest.AnimationSpec? { manifest.animations["idle"] }

    func animation(_ name: String) -> PetManifest.AnimationSpec? {
        manifest.animations[name]
    }

    func frameURL(_ relativePath: String) -> URL {
        url.appendingPathComponent(relativePath)
    }

    var defaultScale: Int {
        min(max(manifest.rendering?.defaultScale ?? 4, 1), 12)
    }

    var scalePresets: [Int] {
        var values = (manifest.rendering?.presets ?? [])
            .filter { (1...12).contains($0) }
        if values.isEmpty {
            values = [defaultScale - 1, defaultScale, defaultScale + 1]
                .filter { (1...12).contains($0) }
        }
        if !values.contains(defaultScale) {
            values.append(defaultScale)
        }
        return Array(Set(values)).sorted()
    }

    var mirrorForFacing: Bool { manifest.rendering?.mirrorForFacing ?? true }
    var squashStretch: Bool { manifest.rendering?.squashStretch ?? true }
    var proceduralMotion: Bool { manifest.rendering?.proceduralMotion ?? true }

    var idleActions: [IdleAction] {
        (manifest.idleActions ?? []).compactMap { spec in
            guard let animation = animation(spec.animation), !animation.frames.isEmpty,
                  animation.fps.isFinite, animation.fps > 0 else { return nil }
            let weight = spec.weight ?? 1
            let cooldown = spec.cooldown ?? 30
            guard weight.isFinite, weight > 0, cooldown.isFinite, cooldown >= 0 else { return nil }
            return IdleAction(
                animation: spec.animation,
                weight: weight,
                cooldown: cooldown,
                duration: Double(animation.frames.count) / animation.fps,
                beforeSleep: spec.beforeSleep ?? false
            )
        }
    }

    var anchors: ResolvedAnchors {
        var resolved = ResolvedAnchors()
        guard let spec = manifest.anchors else { return resolved }
        if let point = Self.normalized(spec.head) { resolved.head = point }
        if let point = Self.normalized(spec.zzz) { resolved.zzz = point }
        if let point = Self.normalized(spec.sweat) { resolved.sweat = point }
        if let point = Self.normalized(spec.speech) { resolved.speech = point }
        return resolved
    }

    var catchSnacks: ResolvedCatchSnacks {
        var resolved = ResolvedCatchSnacks()
        guard let spec = manifest.games?.catchSnacks else { return resolved }
        if let path = spec.snackImage { resolved.snackImageURL = frameURL(path) }
        if let path = spec.bonusImage { resolved.bonusImageURL = frameURL(path) }
        if let animation = spec.catchAnimation { resolved.catchAnimation = animation }
        resolved.finishLines = (spec.finishLines ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return resolved
    }

    var speech: ResolvedSpeech {
        var resolved = ResolvedSpeech()
        guard let spec = manifest.speech else { return resolved }

        func clean(_ values: [String]?) -> [String] {
            guard let values else { return [] }
            return values
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        let categories: [(String, [String])] = [
            ("idle", clean(spec.lines?.idle)),
            ("walk", clean(spec.lines?.walk)),
            ("click", clean(spec.lines?.click)),
            ("drag", clean(spec.lines?.drag)),
        ]
        for (name, values) in categories where !values.isEmpty {
            resolved.lines[name] = values
        }

        resolved.enabled = spec.enabled ?? !resolved.isEmpty
        if let range = spec.every { resolved.every = range.clampedRange }
        if let duration = spec.duration, duration > 0 { resolved.duration = duration }
        if let maxWidth = spec.maxWidth, maxWidth > 0 {
            resolved.maxWidth = min(max(CGFloat(maxWidth), 120), 400)
        }
        if let bubble = spec.bubble {
            if let value = bubble.background.flatMap({ RGBColor(hex: $0) }) {
                resolved.bubble.background = value
            }
            if let value = bubble.text.flatMap({ RGBColor(hex: $0) }) {
                resolved.bubble.text = value
            }
            if let value = bubble.border.flatMap({ RGBColor(hex: $0) }) {
                resolved.bubble.border = value
            }
        }
        return resolved
    }

    var behavior: ResolvedBehavior {
        var resolved = ResolvedBehavior()
        guard let spec = manifest.behavior else { return resolved }

        if let value = spec.walkSpeed, value > 0 {
            resolved.walkSpeed = CGFloat(value)
        }
        if let range = spec.walkDuration {
            resolved.walkDuration = range.clampedRange
        }
        if let range = spec.idleDelay {
            resolved.idleDelay = range.clampedRange
        }
        if spec.autoSleep == false {
            resolved.sleepAfter = nil
        } else if let value = spec.sleepAfter {
            resolved.sleepAfter = value > 0 ? value : nil
        }
        if let value = spec.happyDuration, value > 0 {
            resolved.happyDuration = value
        }
        if let value = spec.jumpVelocity, value > 0 {
            resolved.jumpVelocity = CGFloat(value)
        }
        if let value = spec.gravity, value > 0 {
            resolved.gravity = CGFloat(value)
        }
        if let range = spec.blinkEvery {
            resolved.blinkEvery = range.clampedRange
        }
        if let value = spec.blinkDuration, value > 0 {
            resolved.blinkDuration = value
        }
        if let enabled = spec.idleActionsEnabled { resolved.idleActionsEnabled = enabled }
        if let range = spec.idleActionEvery {
            let values = range.clampedRange
            resolved.idleActionEvery = max(1, values.lowerBound)...max(1, values.upperBound)
        }
        return resolved
    }

    var effects: ResolvedEffects {
        var resolved = ResolvedEffects()
        guard let spec = manifest.effects else { return resolved }

        apply(spec.hearts, to: &resolved.hearts)
        apply(spec.zzz, to: &resolved.zzz)
        apply(spec.dust, to: &resolved.dust)
        apply(spec.sweat, to: &resolved.sweat)
        apply(spec.exclaim, to: &resolved.exclaim)
        apply(spec.sparkles, to: &resolved.sparkles)
        return resolved
    }

    var shadow: ResolvedShadow {
        var resolved = ResolvedShadow()
        guard let spec = manifest.shadow else { return resolved }
        if let enabled = spec.enabled { resolved.enabled = enabled }
        if let width = spec.width, width > 0 { resolved.width = width }
        if let height = spec.height, height > 0 { resolved.height = height }
        if let opacity = spec.opacity { resolved.opacity = min(max(opacity, 0), 1) }
        return resolved
    }

    private static func normalized(_ values: [Double]?) -> NormalizedPoint? {
        guard let values, values.count == 2 else { return nil }
        return NormalizedPoint(
            x: CGFloat(min(max(values[0], 0), 1)),
            y: CGFloat(min(max(values[1], 0), 1))
        )
    }

    private func apply(_ spec: PetManifest.EffectSpec?, to effect: inout ResolvedEffect) {
        guard let spec else { return }
        if let enabled = spec.enabled { effect.enabled = enabled }
        if let tint = spec.tint, let color = RGBColor(hex: tint) { effect.tint = color }
    }
}

// MARK: - Loader / validator

enum PetPackLoader {
    static func load(at url: URL) throws -> PetPack {
        var issues: [PetIssue] = []
        guard let manifest = readManifest(at: url, issues: &issues) else {
            throw PetPackLoadError(issues: issues.isEmpty ? [
                PetIssue(severity: .error, message: "无法读取 \(url.appendingPathComponent("pet.json").path)")
            ] : issues)
        }

        issues.append(contentsOf: validateStructure(manifest: manifest, at: url, checkFiles: true))
        if issues.contains(where: { $0.severity == .error }) {
            throw PetPackLoadError(issues: issues)
        }
        return PetPack(url: url, manifest: manifest)
    }

    static func validate(at url: URL) -> [PetIssue] {
        var issues: [PetIssue] = []
        guard let manifest = readManifest(at: url, issues: &issues) else { return issues }
        issues.append(contentsOf: validateStructure(manifest: manifest, at: url, checkFiles: true))
        return issues
    }

    static func readManifest(at url: URL, issues: inout [PetIssue]) -> PetManifest? {
        let manifestURL = url.appendingPathComponent("pet.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            issues.append(PetIssue(severity: .error, message: "缺少 pet.json"))
            return nil
        }

        do {
            let data = try Data(contentsOf: manifestURL)
            let decoder = JSONDecoder()
            return try decoder.decode(PetManifest.self, from: data)
        } catch {
            issues.append(PetIssue(severity: .error, message: "pet.json 解析失败：\(error.localizedDescription)"))
            return nil
        }
    }

    private static func validateStructure(
        manifest: PetManifest,
        at url: URL,
        checkFiles: Bool
    ) -> [PetIssue] {
        var issues: [PetIssue] = []

        if manifest.formatVersion != 1 {
            issues.append(PetIssue(
                severity: .error,
                message: "不支持的 formatVersion \(manifest.formatVersion)，当前引擎支持 1"
            ))
        }
        if manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(PetIssue(severity: .error, message: "id 不能为空"))
        }
        if manifest.canvas.width <= 0 || manifest.canvas.height <= 0 {
            issues.append(PetIssue(severity: .error, message: "canvas 尺寸必须为正数"))
        } else if !PetAssets.canRender(width: manifest.canvas.width, height: manifest.canvas.height, scale: 1) {
            issues.append(PetIssue(severity: .error, message: "canvas 超出单帧渲染上限"))
        }
        if let scale = manifest.rendering?.defaultScale, scale <= 0 {
            issues.append(PetIssue(severity: .error, message: "rendering.defaultScale 必须为正数"))
        }
        if let presets = manifest.rendering?.presets, presets.contains(where: { $0 <= 0 }) {
            issues.append(PetIssue(severity: .warning, message: "rendering.presets 中的非正数会被忽略"))
        }
        let semanticAnimations: Set<String> = ["idle", "blink", "walk", "sleep", "drag", "fall", "happy"]
        let actions = manifest.idleActions ?? []
        var knownAnimations = semanticAnimations.union(actions.map(\.animation))
        if let animation = manifest.games?.catchSnacks?.catchAnimation {
            knownAnimations.insert(animation)
        }
        for key in manifest.animations.keys where !knownAnimations.contains(key) {
            issues.append(PetIssue(severity: .warning, message: "未知动画名 \(key)，请在 idleActions 中声明以供播放"))
        }
        var actionNames = Set<String>()
        for action in actions {
            if semanticAnimations.contains(action.animation) {
                issues.append(PetIssue(severity: .error, message: "idleActions 不能引用核心动画 \(action.animation)"))
            }
            if !actionNames.insert(action.animation).inserted {
                issues.append(PetIssue(severity: .error, message: "idleActions 重复引用 \(action.animation)"))
            }
            if manifest.animations[action.animation] == nil {
                issues.append(PetIssue(severity: .error, message: "idleActions 引用了不存在的动画 \(action.animation)"))
            }
            if let weight = action.weight, !weight.isFinite || weight <= 0 {
                issues.append(PetIssue(severity: .error, message: "idleActions.\(action.animation).weight 必须大于 0"))
            }
            if let cooldown = action.cooldown, !cooldown.isFinite || cooldown < 0 {
                issues.append(PetIssue(severity: .error, message: "idleActions.\(action.animation).cooldown 不能为负数"))
            }
        }
        if let every = manifest.behavior?.idleActionEvery,
           !every.min.isFinite || !every.max.isFinite || every.min <= 0 || every.max <= 0 {
            issues.append(PetIssue(severity: .error, message: "behavior.idleActionEvery 必须为正数范围"))
        }

        guard let idle = manifest.animations["idle"], !idle.frames.isEmpty else {
            issues.append(PetIssue(severity: .error, message: "缺少必需的 idle 动画"))
            return issues
        }

        for (name, animation) in manifest.animations.sorted(by: { $0.key < $1.key }) {
            if animation.frames.isEmpty {
                issues.append(PetIssue(severity: .error, message: "动画 \(name) 没有帧"))
            }
            if let stride = animation.stridePixels, !stride.isFinite || stride <= 0 {
                issues.append(PetIssue(severity: .error, message: "动画 \(name) 的 stridePixels 必须大于 0"))
            }
            if animation.fps <= 0 {
                issues.append(PetIssue(severity: .error, message: "动画 \(name) 的 fps 必须大于 0"))
            }

            for frame in animation.frames {
                guard checkFiles else { continue }
                let resolved = safeFrameURL(frame, packURL: url)
                if resolved == nil {
                    issues.append(PetIssue(
                        severity: .error,
                        message: "动画 \(name) 的帧路径越界：\(frame)"
                    ))
                    continue
                }
                guard let frameURL = resolved else { continue }
                if !FileManager.default.fileExists(atPath: frameURL.path) {
                    issues.append(PetIssue(
                        severity: .error,
                        message: "动画 \(name) 缺少帧文件：\(frame)"
                    ))
                    continue
                }
                if frameURL.pathExtension.lowercased() != "png" {
                    issues.append(PetIssue(
                        severity: .warning,
                        message: "帧 \(frame) 不是 PNG，透明通道可能不可用"
                    ))
                }
                guard let size = imageSize(at: frameURL) else {
                    issues.append(PetIssue(
                        severity: .error,
                        message: "无法读取帧尺寸：\(frame)"
                    ))
                    continue
                }
                if size.width != manifest.canvas.width || size.height != manifest.canvas.height {
                    issues.append(PetIssue(
                        severity: .error,
                        message: "帧 \(frame) 尺寸 \(size.width)×\(size.height) 与 canvas \(manifest.canvas.width)×\(manifest.canvas.height) 不一致"
                    ))
                }
            }
        }

        if let game = manifest.games?.catchSnacks {
            if let name = game.catchAnimation, manifest.animations[name] == nil {
                issues.append(PetIssue(severity: .error, message: "games.catchSnacks.catchAnimation 引用了不存在的动画 \(name)"))
            }
            for (name, path) in [("snackImage", game.snackImage), ("bonusImage", game.bonusImage)] {
                guard let path else { continue }
                guard let imageURL = safeFrameURL(path, packURL: url) else {
                    issues.append(PetIssue(severity: .error, message: "games.catchSnacks.\(name) 路径越界：\(path)"))
                    continue
                }
                if imageURL.pathExtension.lowercased() != "png" {
                    issues.append(PetIssue(severity: .error, message: "games.catchSnacks.\(name) 需要 PNG 图片"))
                }
                if checkFiles {
                    guard let size = imageSize(at: imageURL) else {
                        issues.append(PetIssue(severity: .error, message: "无法读取游戏图片：\(path)"))
                        continue
                    }
                    if !PetAssets.canRender(width: size.width, height: size.height, scale: 1) {
                        issues.append(PetIssue(severity: .error, message: "游戏图片超出单帧渲染上限：\(path)"))
                    }
                }
            }
        }

        if let anchors = manifest.anchors {
            let entries: [(String, [Double]?)] = [
                ("head", anchors.head), ("zzz", anchors.zzz), ("sweat", anchors.sweat),
                ("speech", anchors.speech),
            ]
            for (name, values) in entries {
                guard let values else { continue }
                if values.count != 2 {
                    issues.append(PetIssue(
                        severity: .warning,
                        message: "anchors.\(name) 需要 [x, y] 两个 0–1 的值，已忽略"
                    ))
                } else if values.contains(where: { $0 < 0 || $0 > 1 }) {
                    issues.append(PetIssue(
                        severity: .warning,
                        message: "anchors.\(name) 超出 0–1，加载时会截断"
                    ))
                }
            }
        }

        if let speech = manifest.speech {
            let groups: [[String]?] = [
                speech.lines?.idle, speech.lines?.walk, speech.lines?.click, speech.lines?.drag,
            ]
            let raw = groups.compactMap { $0 }.flatMap { $0 }
            let cleaned = raw
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            if speech.enabled == true, cleaned.isEmpty {
                issues.append(PetIssue(severity: .warning, message: "speech.enabled 为 true 但没有有效台词"))
            }
            if let every = speech.every, every.min < 0 || every.max < 0 {
                issues.append(PetIssue(severity: .warning, message: "speech.every 不能为负数"))
            }
            if let duration = speech.duration, duration <= 0 {
                issues.append(PetIssue(severity: .warning, message: "speech.duration 必须大于 0"))
            }
            if let maxWidth = speech.maxWidth, maxWidth <= 0 {
                issues.append(PetIssue(severity: .warning, message: "speech.maxWidth 必须大于 0"))
            }
            if raw.count != cleaned.count {
                issues.append(PetIssue(severity: .warning, message: "speech 台词中包含空白行，加载时会忽略"))
            }
        }

        for name in ["walk", "sleep", "drag", "fall", "happy"] where manifest.animations[name] == nil {
            issues.append(PetIssue(severity: .warning, message: "缺少 \(name) 动画，将回退到 idle"))
        }

        if manifest.id != url.lastPathComponent {
            issues.append(PetIssue(
                severity: .warning,
                message: "id「\(manifest.id)」与文件夹名「\(url.lastPathComponent)」不同（以 id 为准）"
            ))
        }

        return issues
    }

    private static func safeFrameURL(_ relative: String, packURL: URL) -> URL? {
        let base = packURL.standardizedFileURL.path
        let resolved = packURL.appendingPathComponent(relative).standardizedFileURL
        guard resolved.path == base || resolved.path.hasPrefix(base + "/") else { return nil }
        return resolved
    }

    private static func imageSize(at url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return imageSize(of: source)
    }

    static func imageSize(of source: CGImageSource) -> (width: Int, height: Int)? {
        guard CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {
            return nil
        }
        return (width, height)
    }
}

private extension PetManifest.RangeSpec {
    var clampedRange: ClosedRange<Double> {
        let low = Swift.max(0, Swift.min(min, max))
        let high = Swift.max(low, Swift.max(min, max))
        return low...high
    }
}
