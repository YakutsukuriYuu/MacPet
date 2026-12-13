// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DeskPet",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "DeskPet", targets: ["DeskPet"])
    ],
    targets: [
        // Pinned to the official Sparkle 2.10.1 SwiftPM artifact.
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "4c2e48a3e50ebcc2c88a58a4c7264a1a99c3c31857ce754357afb9cdb323022a"
        ),
        .executableTarget(
            name: "DeskPet", dependencies: ["Sparkle"], path: "Sources/DeskPet",
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                "-Xlinker", "-rpath", "-Xlinker", "@executable_path"
            ])]
        ),
        .testTarget(name: "DeskPetTests", dependencies: ["DeskPet"])
    ]
)
