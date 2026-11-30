import CoreGraphics
import Foundation

enum Prefs {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let scales = "petScales"
        static let legacyScale = "petScale"
        static let visible = "petVisible"
        static let x = "petX"
        static let petID = "selectedPetID"
    }

    static var selectedPetID: String? {
        get { defaults.string(forKey: Key.petID) }
        set { defaults.set(newValue, forKey: Key.petID) }
    }

    static func scale(for petID: String, fallback: Int) -> Int {
        if let stored = defaults.dictionary(forKey: Key.scales) as? [String: Int],
           let value = stored[petID] {
            return value
        }
        // Migrate the single-pet setting from earlier versions.
        let legacy = defaults.integer(forKey: Key.legacyScale)
        if petID == "orange-cat", (1...12).contains(legacy) {
            return legacy
        }
        return fallback
    }

    static func setScale(_ scale: Int, for petID: String) {
        var stored = defaults.dictionary(forKey: Key.scales) as? [String: Int] ?? [:]
        stored[petID] = scale
        defaults.set(stored, forKey: Key.scales)
    }

    static func overrides(for petID: String) -> PetOverrides {
        guard let data = defaults.data(forKey: overridesKey(for: petID)),
              let value = try? JSONDecoder().decode(PetOverrides.self, from: data) else {
            return PetOverrides()
        }
        return value
    }

    static func setOverrides(_ overrides: PetOverrides, for petID: String) {
        if overrides.isEmpty {
            clearOverrides(for: petID)
            return
        }
        guard let data = try? JSONEncoder().encode(overrides) else { return }
        defaults.set(data, forKey: overridesKey(for: petID))
    }

    static func clearOverrides(for petID: String) {
        defaults.removeObject(forKey: overridesKey(for: petID))
    }

    private static func overridesKey(for petID: String) -> String {
        "petOverrides.\(petID)"
    }

    static var visible: Bool {
        get {
            if defaults.object(forKey: Key.visible) == nil { return true }
            return defaults.bool(forKey: Key.visible)
        }
        set { defaults.set(newValue, forKey: Key.visible) }
    }

    static var savedX: CGFloat? {
        get {
            guard defaults.object(forKey: Key.x) != nil else { return nil }
            return CGFloat(defaults.double(forKey: Key.x))
        }
        set {
            if let newValue {
                defaults.set(Double(newValue), forKey: Key.x)
            } else {
                defaults.removeObject(forKey: Key.x)
            }
        }
    }
}
