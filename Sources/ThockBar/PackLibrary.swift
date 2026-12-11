import Foundation
import ThockCore

/// A sound pack the app can play: bundled in the app or imported by the user.
struct PackEntry: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let group: String
    let stemColor: UInt32
    let folder: URL
    let isBundled: Bool
}

enum PackLibrary {
    static let defaultID = "cherrymx-black-pbt"
    static let importedGroup = "Imported"

    /// Display info for the bundled Mechvibes recordings (CC BY 4.0), in display order.
    private static let bundled: [(id: String, name: String, subtitle: String, group: String, color: UInt32)] = [
        ("cherrymx-black-pbt", "Cherry MX Black", "Linear · PBT keycaps", "Cherry MX", 0x111111),
        ("cherrymx-black-abs", "Cherry MX Black", "Linear · ABS keycaps", "Cherry MX", 0x111111),
        ("cherrymx-red-abs", "Cherry MX Red", "Linear · ABS keycaps", "Cherry MX", 0xE0383E),
        ("cherrymx-brown-pbt", "Cherry MX Brown", "Tactile · PBT keycaps", "Cherry MX", 0x7A4A24),
        ("cherrymx-brown-abs", "Cherry MX Brown", "Tactile · ABS keycaps", "Cherry MX", 0x7A4A24),
        ("cherrymx-blue-pbt", "Cherry MX Blue", "Clicky · PBT keycaps", "Cherry MX", 0x2F80ED),
        ("cherrymx-blue-abs", "Cherry MX Blue", "Clicky · ABS keycaps", "Cherry MX", 0x2F80ED),
        ("topre-purple-hybrid-pbt", "Topre Purple Hybrid", "Electro-capacitive · PBT", "Topre", 0x7E57C2),
        ("eg-crystal-purple", "Everglide Crystal Purple", "Everglide", "Everglide", 0xB497E7),
        ("eg-oreo", "Everglide Oreo", "Everglide", "Everglide", 0x2B2B2B),
        ("eg-oreo-classic", "Everglide Oreo Classic", "Everglide", "Everglide", 0x5A5A5A),
    ]

    static var groupOrder: [String] { ["Cherry MX", "Topre", "Everglide", importedGroup] }

    private static var bundledDir: URL? { Bundle.main.resourceURL?.appendingPathComponent("Packs") }

    static var userDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ThockBar/Packs", isDirectory: true)
    }

    static func all() -> [PackEntry] {
        var out: [PackEntry] = []
        if let dir = bundledDir {
            for b in bundled where FileManager.default.fileExists(atPath: dir.appendingPathComponent(b.id).path) {
                out.append(PackEntry(id: b.id, name: b.name, subtitle: b.subtitle, group: b.group,
                                     stemColor: b.color, folder: dir.appendingPathComponent(b.id), isBundled: true))
            }
        }
        let folders = (try? FileManager.default.contentsOfDirectory(at: userDir, includingPropertiesForKeys: nil)) ?? []
        for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("config.json")),
                  let pack = try? SoundPack(configData: data) else { continue }
            out.append(PackEntry(id: "user:" + folder.lastPathComponent, name: pack.name,
                                 subtitle: pack.author.map { "by \($0)" } ?? "Imported pack",
                                 group: importedGroup, stemColor: color(for: folder.lastPathComponent),
                                 folder: folder, isBundled: false))
        }
        return out
    }

    enum ImportError: LocalizedError {
        case noConfig, missingAudio(String), unzipFailed
        var errorDescription: String? {
            switch self {
            case .noConfig: "No config.json found. Pick a Mechvibes pack folder or ZIP."
            case .missingAudio(let f): "The pack's audio file \(f) is missing."
            case .unzipFailed: "Couldn't open the ZIP file."
            }
        }
    }

    /// Imports a Mechvibes pack folder or ZIP into the user's pack folder.
    static func importPack(from url: URL) throws -> PackEntry {
        let fm = FileManager.default
        var source = url
        var tempDir: URL?
        defer { if let tempDir { try? fm.removeItem(at: tempDir) } }

        if url.pathExtension.lowercased() == "zip" {
            let tmp = fm.temporaryDirectory.appendingPathComponent("thockbar-import-\(UUID().uuidString)")
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            tempDir = tmp
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-x", "-k", url.path, tmp.path]
            try p.run(); p.waitUntilExit()
            guard p.terminationStatus == 0 else { throw ImportError.unzipFailed }
            source = tmp
        }
        // config.json may sit at the top or one folder down (zips often wrap a folder).
        if !fm.fileExists(atPath: source.appendingPathComponent("config.json").path) {
            let subs = (try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
            guard let inner = subs.first(where: { fm.fileExists(atPath: $0.appendingPathComponent("config.json").path) })
            else { throw ImportError.noConfig }
            source = inner
        }
        let pack = try SoundPack(configData: Data(contentsOf: source.appendingPathComponent("config.json")))
        for file in pack.audioFiles where !fm.fileExists(atPath: source.appendingPathComponent(file).path) {
            throw ImportError.missingAudio(file)
        }

        try fm.createDirectory(at: userDir, withIntermediateDirectories: true)
        let base = sanitize(pack.id ?? source.lastPathComponent)
        var dest = userDir.appendingPathComponent(base)
        var n = 2
        while fm.fileExists(atPath: dest.path) { dest = userDir.appendingPathComponent("\(base)-\(n)"); n += 1 }
        try fm.copyItem(at: source, to: dest)
        return all().first { $0.folder.standardizedFileURL == dest.standardizedFileURL }!
    }

    static func remove(_ entry: PackEntry) throws {
        guard !entry.isBundled else { return }
        try FileManager.default.removeItem(at: entry.folder)
    }

    private static func sanitize(_ s: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(s.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        return cleaned.isEmpty ? "pack" : cleaned
    }

    private static func color(for name: String) -> UInt32 {
        let palette: [UInt32] = [0xE8D3B0, 0x2BB59A, 0xF2C94C, 0xD7263D, 0x7E57C2, 0x2F80ED, 0xF4B6C2]
        let h = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return palette[h % palette.count]
    }
}
