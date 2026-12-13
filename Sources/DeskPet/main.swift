import AppKit
import Sparkle

let arguments = CommandLine.arguments

func argument(after flag: String) -> String? {
    guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else {
        return nil
    }
    return arguments[index + 1]
}

let petsDirPath = argument(after: "--pets-dir")
let snapshotPath = argument(after: "--snapshot-window")
let petIDOverride = argument(after: "--pet")
let demoMode = arguments.contains("--demo")
let demoActionsMode = arguments.contains("--demo-actions")
let catchSnacksMode = arguments.contains("--catch-snacks")
let settingsMode = arguments.contains("--settings")
let shopMode = arguments.contains("--shop")
let areaSelectionMode = arguments.contains("--select-area")
let settingsTestMode = arguments.contains("--settings-test")

if arguments.contains("--list-pets") {
    exit(PetCLI.listPets(petsDir: petsDirPath))
}

if let path = argument(after: "--validate-pet") {
    exit(PetCLI.validatePet(at: path))
}

if let index = arguments.firstIndex(of: "--export-preview") {
    guard index + 2 < arguments.count else {
        FileHandle.standardError.write(Data("usage: DeskPet --export-preview <pet-dir> <out.png>\n".utf8))
        exit(2)
    }
    exit(PetCLI.exportPreview(petDir: arguments[index + 1], out: arguments[index + 2]))
}

let application = NSApplication.shared
if arguments.contains("--validate-updater") {
    let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    do {
        // Validate the actual signed bundle before the first scheduled update cycle.
        try controller.updater.start()
        print("Sparkle updater started successfully")
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("Sparkle startup failed: \(error as NSError)\n".utf8))
        exit(1)
    }
}

let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
