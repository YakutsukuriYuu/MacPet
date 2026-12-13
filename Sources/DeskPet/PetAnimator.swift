import Foundation

/// Resolves semantic states to a pack's animations and samples the current frame.
final class PetAnimator {
    enum Semantic: String {
        case idle
        case blink
        case walk
        case sleep
        case drag
        case fall
        case happy
    }

    private let pack: PetPack
    private var currentSemantic: Semantic?
    private var stateStartedAt: TimeInterval = 0

    init(pack: PetPack) {
        self.pack = pack
    }

    func framePath(at now: TimeInterval, semantic: Semantic, walkPixels: Double? = nil) -> String? {
        if semantic != currentSemantic {
            currentSemantic = semantic
            stateStartedAt = now
        }

        guard let animation = pack.animation(semantic.rawValue) ?? pack.idleAnimation else {
            return nil
        }
        let looping = animation.loop ?? true
        if semantic == .walk, looping, let walkPixels, let stride = animation.stridePixels,
           !animation.frames.isEmpty, stride > 0 {
            let phase = walkPixels.truncatingRemainder(dividingBy: stride) / stride
            let count = animation.frames.count
            return animation.frames[min(count - 1, Int(phase * Double(count)))]
        }
        // Keep idle/walk in phase across a blink; entry animations start at frame 0.
        let elapsed = looping && (semantic == .idle || semantic == .walk)
            ? now : max(0, now - stateStartedAt)
        return sample(animation, elapsed: elapsed, looping: looping)
    }

    func framePath(at now: TimeInterval, playback: IdleActionPlayback) -> String? {
        guard let animation = pack.animation(playback.animation) else { return nil }
        return sample(animation, elapsed: max(0, now - playback.startedAt), looping: false)
    }

    func reset() {
        currentSemantic = nil
    }

    private func sample(
        _ animation: PetManifest.AnimationSpec,
        elapsed: TimeInterval,
        looping: Bool
    ) -> String? {
        guard !animation.frames.isEmpty else { return nil }
        let count = animation.frames.count
        let position = elapsed * max(animation.fps, 0.01)
        let index = looping
            ? Int(position.truncatingRemainder(dividingBy: Double(count)))
            : Int(min(Double(count - 1), position))
        return animation.frames[max(0, index)]
    }
}
