import CoreGraphics

/// A game controls position through PetBrain; its collision space stays on one screen.
struct PetGameContext {
    let pack: PetPack
    let screenNumber: UInt32
    let screenFrame: CGRect
    let arenaFrame: CGRect
    let petFrame: CGRect
    let scale: Int
}
