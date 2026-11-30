import Combine
import Foundation

struct SettingsDraft: Equatable {
    var scale: Int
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
    @Published var draft = SettingsDraft(
        scale: 4,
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
    private var isRefreshing = false

    init(brain: PetBrain) {
        self.brain = brain
        refresh()
    }

    deinit {
        applyWork?.cancel()
    }

    func refresh() {
        guard let brain else { return }
        let snapshot = brain.settingsSnapshot

        isRefreshing = true
        petName = snapshot.petName
        scalePresets = snapshot.scalePresets
        isHidden = snapshot.isHidden
        idleActionCount = snapshot.idleActionCount

        let newDraft = SettingsDraft(
            scale: snapshot.scale,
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
        isRefreshing = false
    }

    func scheduleApply() {
        guard !isRefreshing, draft != lastApplied else { return }
        applyWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.apply() }
        applyWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
    }

    private func apply() {
        guard let brain, draft != lastApplied else { return }
        lastApplied = draft

        if draft.scale != brain.scale {
            brain.changeScale(draft.scale)
        }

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
        brain.setOverrides(overrides)
    }

    func reset() {
        applyWork?.cancel()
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
