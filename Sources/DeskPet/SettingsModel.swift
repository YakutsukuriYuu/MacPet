import Combine
import Foundation

struct SettingsDraft: Equatable {
    var walkSpeed: Double
    var autoSleep: Bool
    var sleepAfter: Double
    var jumpVelocity: Double
    var idleActionsEnabled: Bool
    var speechEnabled: Bool
    var speechIntervalMin: Double
    var speechIntervalMax: Double
    var speechDuration: Double
    var hearts: Bool
    var zzz: Bool
    var dust: Bool
    var sweat: Bool
    var exclaim: Bool
    var sparkles: Bool
    var shadowEnabled: Bool
    var shadowOpacity: Double
}

final class SettingsModel: ObservableObject {
    @Published private(set) var scale: Int
    @Published var draft = SettingsDraft(
        walkSpeed: 55,
        autoSleep: true,
        sleepAfter: 90,
        jumpVelocity: 560,
        idleActionsEnabled: true,
        speechEnabled: false,
        speechIntervalMin: 45,
        speechIntervalMax: 110,
        speechDuration: 4,
        hearts: true,
        zzz: true,
        dust: true,
        sweat: true,
        exclaim: true,
        sparkles: true,
        shadowEnabled: true,
        shadowOpacity: 0.62
    )
    @Published private(set) var petName = ""
    @Published private(set) var scalePresets: [Int] = []
    @Published private(set) var isHidden = false
    @Published private(set) var idleActionCount = 0

    var onClose: (() -> Void)?

    private weak var brain: PetBrain?
    private var lastApplied: SettingsDraft?
    private var applyWork: DispatchWorkItem?
    private var draftPetID: String

    init(brain: PetBrain) {
        self.brain = brain
        draftPetID = brain.petID
        scale = brain.scale
        brain.$scale.assign(to: &$scale)
        refresh()
    }

    func changeScale(_ value: Int) {
        brain?.changeScale(value)
    }

    deinit {
        applyWork?.cancel()
    }

    func refresh() {
        guard let brain else { return }
        if applyWork != nil {
            applyWork?.cancel()
            apply()
        }
        let snapshot = brain.settingsSnapshot
        draftPetID = snapshot.petID
        petName = snapshot.petName
        scalePresets = snapshot.scalePresets
        isHidden = snapshot.isHidden
        idleActionCount = snapshot.idleActionCount

        let newDraft = SettingsDraft(
            walkSpeed: Double(snapshot.behavior.walkSpeed),
            autoSleep: snapshot.behavior.sleepAfter != nil,
            sleepAfter: snapshot.behavior.sleepAfter ?? 90,
            jumpVelocity: Double(snapshot.behavior.jumpVelocity),
            idleActionsEnabled: snapshot.behavior.idleActionsEnabled,
            speechEnabled: snapshot.speech.enabled,
            speechIntervalMin: snapshot.speech.every.lowerBound,
            speechIntervalMax: snapshot.speech.every.upperBound,
            speechDuration: snapshot.speech.duration,
            hearts: snapshot.effects.hearts.enabled,
            zzz: snapshot.effects.zzz.enabled,
            dust: snapshot.effects.dust.enabled,
            sweat: snapshot.effects.sweat.enabled,
            exclaim: snapshot.effects.exclaim.enabled,
            sparkles: snapshot.effects.sparkles.enabled,
            shadowEnabled: snapshot.shadow.enabled,
            shadowOpacity: snapshot.shadow.opacity
        )
        draft = newDraft
        lastApplied = newDraft
    }

    func scheduleApply() {
        applyWork?.cancel()
        applyWork = nil
        guard draft != lastApplied else { return }
        let work = DispatchWorkItem { [weak self] in self?.apply() }
        applyWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func apply() {
        applyWork = nil
        guard let brain, draft != lastApplied else { return }
        lastApplied = draft

        let intervalLow = min(draft.speechIntervalMin, draft.speechIntervalMax)
        let intervalHigh = max(draft.speechIntervalMin, draft.speechIntervalMax)

        let overrides = PetOverrides(
            behavior: BehaviorOverrides(
                walkSpeed: draft.walkSpeed,
                autoSleep: draft.autoSleep,
                sleepAfter: draft.autoSleep ? draft.sleepAfter : nil,
                jumpVelocity: draft.jumpVelocity,
                idleActionsEnabled: draft.idleActionsEnabled
            ),
            effects: EffectsOverrides(
                hearts: draft.hearts,
                zzz: draft.zzz,
                dust: draft.dust,
                sweat: draft.sweat,
                exclaim: draft.exclaim,
                sparkles: draft.sparkles
            ),
            speech: SpeechOverrides(
                enabled: draft.speechEnabled,
                intervalMin: intervalLow,
                intervalMax: intervalHigh,
                duration: draft.speechDuration
            ),
            shadow: ShadowOverrides(
                enabled: draft.shadowEnabled,
                opacity: draft.shadowOpacity
            )
        )
        if brain.petID == draftPetID {
            brain.setOverrides(overrides)
        } else {
            // Pack switching refreshes the panel after the brain has changed pets.
            Prefs.setOverrides(overrides, for: draftPetID)
        }
    }

    func reset() {
        applyWork?.cancel()
        applyWork = nil
        brain?.resetCustomization()
        refresh()
    }

    func toggleVisibility() {
        brain?.toggleVisibility()
        refresh()
    }

    func recenter() {
        brain?.recenter()
    }

    func close() {
        onClose?()
    }
}
