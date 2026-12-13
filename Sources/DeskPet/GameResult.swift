import Foundation

/// Desktop and windowed games share the same high-score and reward rules.
struct GameResult {
    let coins: Int
    let best: Int
    let newBest: Bool

    static func settle(gameID: String, petID: String, score: Int, completed: Bool,
                       token: UUID, economy: EconomyStore?) -> GameResult {
        let coins = completed ? (economy?.awardGameScore(score, sessionID: token, completed: true) ?? 0) : 0
        let newBest = completed && Prefs.recordScore(score, for: gameID, petID: petID)
        return GameResult(coins: coins, best: Prefs.highScore(for: gameID, petID: petID), newBest: newBest)
    }
}
