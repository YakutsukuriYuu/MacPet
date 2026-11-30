import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PetCLI {
    static func listPets(petsDir: String?) -> Int32 {
        let library = PetLibrary(petsDir: petsDir.map { URL(fileURLWithPath: $0) })
        let packs = library.reload()
        for pack in packs {
            print("\(pack.id)\t\(pack.displayName)\t\(pack.url.path)")
        }
        for issue in library.issues {
            FileHandle.standardError.write(Data("warning: \(issue)\n".utf8))
        }
        if packs.isEmpty {
            FileHandle.standardError.write(Data("no pet packs found\nsearched:\n".utf8))
            for url in library.searchPaths {
                FileHandle.standardError.write(Data("  \(url.path)\n".utf8))
            }
            return 1
        }
        return 0
    }

    static func validatePet(at path: String) -> Int32 {
        let url = URL(fileURLWithPath: path).standardizedFileURL
        let issues = PetPackLoader.validate(at: url)
        for issue in issues {
            print(issue.description)
        }
        let errors = issues.filter { $0.severity == .error }.count
        let warnings = issues.count - errors
        if errors == 0 {
            print("OK (\(warnings) warning\(warnings == 1 ? "" : "s"))")
            return 0
        }
        print("FAILED (\(errors) error\(errors == 1 ? "" : "s"), \(warnings) warning\(warnings == 1 ? "" : "s"))")
        return 1
    }

    static func exportPreview(petDir: String, out: String) -> Int32 {
        let url = URL(fileURLWithPath: petDir).standardizedFileURL
        let pack: PetPack
        do {
            pack = try PetPackLoader.load(at: url)
        } catch {
            FileHandle.standardError.write(Data("cannot load pet: \(error.localizedDescription)\n".utf8))
            return 1
        }

        let semanticOrder = ["idle", "blink", "walk", "sleep", "happy", "drag", "fall"]
        var ordered: [(String, PetManifest.AnimationSpec)] = []
        for name in semanticOrder {
            if let animation = pack.animation(name) {
                ordered.append((name, animation))
            }
        }
        for (name, animation) in pack.manifest.animations.sorted(by: { $0.key < $1.key })
        where !semanticOrder.contains(name) {
            ordered.append((name, animation))
        }
        guard !ordered.isEmpty else {
            FileHandle.standardError.write(Data("pet has no animations\n".utf8))
            return 1
        }

        let scale = 4
        let cellWidth = pack.canvasWidth * scale
        let cellHeight = pack.canvasHeight * scale
        let gapX = 8
        let gapY = 12
        let margin = 12
        let columns = ordered.map { $0.1.frames.count }.max() ?? 1
        let rows = ordered.count
        let width = margin * 2 + columns * cellWidth + max(0, columns - 1) * gapX
        let height = margin * 2 + rows * cellHeight + max(0, rows - 1) * gapY

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            FileHandle.standardError.write(Data("cannot create preview canvas\n".utf8))
            return 1
        }

        // Checkerboard background.
        context.setFillColor(CGColor(red: 0.886, green: 0.886, blue: 0.886, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0.776, green: 0.776, blue: 0.776, alpha: 1))
        let check = 10
        for y in stride(from: 0, to: height, by: check) {
            for x in stride(from: 0, to: width, by: check) {
                if ((x / check) + (y / check)) % 2 == 0 {
                    context.fill(CGRect(x: x, y: y, width: check, height: check))
                }
            }
        }

        let assets = PetAssets(pack: pack)
        context.interpolationQuality = .none
        context.setShouldAntialias(false)

        for (row, entry) in ordered.enumerated() {
            let y = height - margin - (row + 1) * cellHeight - row * gapY
            for (column, frame) in entry.1.frames.enumerated() {
                let x = margin + column * (cellWidth + gapX)
                guard let image = assets.image(path: frame, scale: scale, facing: .right) else { continue }
                context.draw(image, in: CGRect(x: x, y: y, width: cellWidth, height: cellHeight))
            }
        }

        guard let sheet = context.makeImage() else { return 1 }
        let outputURL = URL(fileURLWithPath: out)
        guard let destination = CGImageDestinationCreateWithURL(
            outputURL as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            FileHandle.standardError.write(Data("cannot write \(out)\n".utf8))
            return 1
        }
        CGImageDestinationAddImage(destination, sheet, nil)
        guard CGImageDestinationFinalize(destination) else {
            FileHandle.standardError.write(Data("cannot finalize \(out)\n".utf8))
            return 1
        }

        print("wrote \(out)")
        print("rows: " + ordered.map { $0.0 }.joined(separator: ", "))
        return 0
    }
}
