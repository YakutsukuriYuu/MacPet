import Foundation

struct PetSummary: Equatable {
    let id: String
    let name: String
    let url: URL
    let isUserPack: Bool
}

/// Discovers pet packs in the user folder, the app bundle and (for development)
/// the repository's Resources/Pets folder.
final class PetLibrary {
    static var appSupportFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MacPet", isDirectory: true)
    }

    static var userPetsURL: URL {
        appSupportFolder.appendingPathComponent("Pets", isDirectory: true)
    }

    private let explicitPetsDir: URL?
    private(set) var packs: [PetPack] = []
    private(set) var issues: [String] = []

    init(petsDir: URL? = nil) {
        explicitPetsDir = petsDir
    }

    var summaries: [PetSummary] {
        let userPath = Self.userPetsURL.standardizedFileURL.path
        return packs.map { pack in
            PetSummary(
                id: pack.id,
                name: pack.displayName,
                url: pack.url,
                isUserPack: pack.url.standardizedFileURL.path.hasPrefix(userPath)
            )
        }
    }

    static func ensureUserFolder() {
        try? FileManager.default.createDirectory(
            at: userPetsURL,
            withIntermediateDirectories: true,
            attributes: nil
        )
    }

    var searchPaths: [URL] {
        var paths: [URL] = []
        if let explicitPetsDir {
            paths.append(explicitPetsDir)
        }
        paths.append(Self.userPetsURL)

        if let resources = Bundle.main.resourceURL {
            paths.append(resources.appendingPathComponent("Pets", isDirectory: true))
        }
        if Bundle.main.bundleURL.pathExtension != "app" {
            paths.append(
                URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
                    .appendingPathComponent("Resources/Pets", isDirectory: true)
            )
        }

        var seen: Set<String> = []
        return paths.filter { url in
            let path = url.standardizedFileURL.path
            guard !seen.contains(path) else { return false }
            seen.insert(path)
            return true
        }
    }

    @discardableResult
    func reload() -> [PetPack] {
        packs = []
        issues = []
        var seenIDs: Set<String> = []

        for root in searchPaths {
            guard isDirectory(root) else { continue }
            for candidate in packCandidates(in: root) {
                do {
                    let pack = try PetPackLoader.load(at: candidate)
                    guard !seenIDs.contains(pack.id) else {
                        issues.append("角色 id「\(pack.id)」重复，已忽略 \(candidate.path)")
                        continue
                    }
                    seenIDs.insert(pack.id)
                    packs.append(pack)
                } catch {
                    issues.append("\(candidate.path)：\(error.localizedDescription)")
                }
            }
        }

        packs.sort { lhs, rhs in
            lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
        }
        return packs
    }

    func pack(id: String) -> PetPack? {
        packs.first { $0.id == id }
    }

    private func packCandidates(in root: URL) -> [URL] {
        let manifest = root.appendingPathComponent("pet.json")
        if FileManager.default.fileExists(atPath: manifest.path) {
            return [root]
        }
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return children.filter { url in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            let isDir = values?.isDirectory ?? false
            return isDir && FileManager.default.fileExists(atPath: url.appendingPathComponent("pet.json").path)
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        return values?.isDirectory ?? false
    }
}
