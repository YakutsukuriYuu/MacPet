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

    func framePath(at now: TimeInterval, semantic: Semantic) -> String? {
        if semantic != currentSemantic {
            currentSemantic = semantic
            stateStartedAt = now
        }

        guard let animation = pack.animation(semantic.rawValue) ?? pack.idleAnimation,
              !animation.frames.isEmpty else {
            return nil
        }

        let count = animation.frames.count
        let fps = max(animation.fps, 0.01)
        let elapsed = max(0, now - stateStartedAt)
        let index: Int
        if animation.loop ?? true {
            // idle/walk keep a global phase so a blink doesn't reset the cycle;
            // entry animations (happy, drag, sleep...) start at frame 0.
            let clock = (semantic == .idle || semantic == .walk) ? now : elapsed
            index = Int(clock * fps) % count
        } else {
            index = min(count - 1, max(0, Int(elapsed * fps)))
        }
        return animation.frames[index]
    }

    func reset() {
        currentSemantic = nil
    }
}
