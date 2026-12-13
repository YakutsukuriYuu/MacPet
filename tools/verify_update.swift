// Release gate: verify both signatures against the public key in the shipped app.
import CryptoKit
import Foundation

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data("Invalid Sparkle release: \(reason)\n".utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 4, let app = Bundle(path: args[1]),
      let version = app.infoDictionary?["CFBundleShortVersionString"] as? String,
      let encoded = app.infoDictionary?["SUPublicEDKey"] as? String,
      let raw = Data(base64Encoded: encoded) else { fail("expected app, appcast and ZIP") }
let key = try Curve25519.Signing.PublicKey(rawRepresentation: raw)
let feed = try Data(contentsOf: URL(fileURLWithPath: args[2]))
let zip = URL(fileURLWithPath: args[3])
let archive = try Data(contentsOf: zip)

// Sparkle appends its signature comment after the signed XML bytes.
guard let trailer = feed.range(of: Data("<!-- sparkle-signatures:".utf8), options: .backwards),
      let text = String(data: feed[trailer.lowerBound...], encoding: .utf8),
      let line = text.split(separator: "\n").first(where: { $0.hasPrefix("edSignature: ") }),
      let signature = Data(base64Encoded: String(line.dropFirst("edSignature: ".count))),
      key.isValidSignature(signature, for: feed[..<trailer.lowerBound]) else { fail("feed signature") }

let xml = try XMLDocument(data: feed)
let items = try xml.nodes(forXPath: "/rss/channel/item")
let expected = "https://github.com/YakutsukuriYuu/MacPet/releases/download/v\(version)/\(zip.lastPathComponent)"
guard items.count == 1, let item = items.first as? XMLElement,
      item.elements(forName: "sparkle:version").first?.stringValue == version,
      let enclosure = item.elements(forName: "enclosure").first,
      enclosure.attribute(forName: "url")?.stringValue == expected,
      let value = enclosure.attribute(forName: "sparkle:edSignature")?.stringValue,
      let zipSignature = Data(base64Encoded: value),
      key.isValidSignature(zipSignature, for: archive) else { fail("version, URL or archive signature") }
print("Verified MacPet \(version) appcast and ZIP")
