import Foundation

// MARK: - Per-pet user overrides

struct BehaviorOverrides: Codable, Equatable {
    var walkSpeed: Double?
    var autoSleep: Bool?
    var sleepAfter: Double?
    var jumpVelocity: Double?
    var idleActionsEnabled: Bool?
}

struct EffectsOverrides: Codable, Equatable {
    var hearts: Bool?
    var zzz: Bool?
    var dust: Bool?
    var sweat: Bool?
    var exclaim: Bool?
    var sparkles: Bool?
}

struct SpeechOverrides: Codable, Equatable {
    var enabled: Bool?
    var intervalMin: Double?
    var intervalMax: Double?
    var duration: Double?
}

struct ShadowOverrides: Codable, Equatable {
    var enabled: Bool?
    var opacity: Double?
}

/// Stored per pet in UserDefaults. `nil` fields keep the pack's defaults.
struct PetOverrides: Codable, Equatable {
    var behavior: BehaviorOverrides?
    var effects: EffectsOverrides?
    var speech: SpeechOverrides?
    var shadow: ShadowOverrides?

    var isEmpty: Bool {
        behavior == nil && effects == nil && speech == nil && shadow == nil
    }
}

struct PetSettingsSnapshot {
    let petID: String
    let petName: String
    let scale: Int
    let scalePresets: [Int]
    let behavior: ResolvedBehavior
    let effects: ResolvedEffects
    let speech: ResolvedSpeech
    let shadow: ResolvedShadow
    let idleActionCount: Int
    let isHidden: Bool
}

// MARK: - Merging overrides on top of pack defaults

extension ResolvedBehavior {
    func applying(_ overrides: BehaviorOverrides?) -> ResolvedBehavior {
        guard let overrides else { return self }
        var result = self

        if let value = overrides.walkSpeed, value > 0 {
            result.walkSpeed = CGFloat(value)
        }
        if let value = overrides.jumpVelocity, value > 0 {
            result.jumpVelocity = CGFloat(value)
        }
        if let enabled = overrides.idleActionsEnabled { result.idleActionsEnabled = enabled }

        if let autoSleep = overrides.autoSleep {
            if autoSleep {
                if let value = overrides.sleepAfter, value > 0 {
                    result.sleepAfter = value
                } else if result.sleepAfter == nil {
                    result.sleepAfter = 90
                }
            } else {
                result.sleepAfter = nil
            }
        } else if let value = overrides.sleepAfter {
            result.sleepAfter = value > 0 ? value : nil
        }
        return result
    }
}

extension ResolvedEffects {
    func applying(_ overrides: EffectsOverrides?) -> ResolvedEffects {
        guard let overrides else { return self }
        var result = self

        if let value = overrides.hearts { result.hearts.enabled = value }
        if let value = overrides.zzz { result.zzz.enabled = value }
        if let value = overrides.dust { result.dust.enabled = value }
        if let value = overrides.sweat { result.sweat.enabled = value }
        if let value = overrides.exclaim { result.exclaim.enabled = value }
        if let value = overrides.sparkles { result.sparkles.enabled = value }
        return result
    }
}

extension ResolvedSpeech {
    func applying(_ overrides: SpeechOverrides?) -> ResolvedSpeech {
        guard let overrides else { return self }
        var result = self

        if let value = overrides.enabled {
            result.enabled = value
        }

        var low = result.every.lowerBound
        var high = result.every.upperBound
        if let value = overrides.intervalMin, value > 0 { low = value }
        if let value = overrides.intervalMax, value > 0 { high = value }
        if high < low { swap(&low, &high) }
        result.every = max(1, low)...max(1, high)

        if let value = overrides.duration, value > 0 {
            result.duration = value
        }
        return result
    }
}

extension ResolvedShadow {
    func applying(_ overrides: ShadowOverrides?) -> ResolvedShadow {
        guard let overrides else { return self }
        var result = self

        if let value = overrides.enabled {
            result.enabled = value
        }
        if let value = overrides.opacity {
            result.opacity = min(max(value, 0), 1)
        }
        return result
    }
}
