import Foundation

/// A slice of an audio file: the sound of one key going down or coming up.
public struct Segment: Hashable, Sendable {
    /// Audio file path, relative to the pack folder.
    public let file: String
    /// Start and end within that file, in milliseconds. `end == nil` means to the end of the file.
    public let startMs: Double
    public let endMs: Double?

    public init(file: String, startMs: Double, endMs: Double?) {
        self.file = file; self.startMs = startMs; self.endMs = endMs
    }
}

public struct KeySound: Equatable, Sendable {
    public let press: Segment
    public let release: Segment?
}

public enum SoundPackError: Error, Equatable, CustomStringConvertible {
    case invalidJSON
    case noKeys
    case unsupportedVersion(String)

    public var description: String {
        switch self {
        case .invalidJSON: "config.json isn't a valid sound pack config."
        case .noKeys: "The pack doesn't define any keyboard keys."
        case .unsupportedVersion(let v): "Unsupported pack version \(v)."
        }
    }
}

/// A Mechvibes-format keyboard sound pack (config v1 or v2, "single" or "multi"),
/// resolved to one press (and optional release) segment per key name.
public struct SoundPack: Sendable {
    public let id: String?
    public let name: String
    public let author: String?
    public let randomPitch: Bool
    /// Keyed by `KeyboardEvent.code` names ("KeyA", "Space", ...).
    public let keys: [String: KeySound]

    /// Every audio file the pack's keys refer to.
    public var audioFiles: Set<String> { Set(keys.values.flatMap { [$0.press.file, $0.release?.file].compactMap { $0 } }) }

    /// Sound for a key, falling back to a letter key (deterministically chosen) when the pack
    /// doesn't define it, so every key makes a sound.
    public func sound(forCode code: String) -> KeySound? {
        if let s = keys[code] { return s }
        let letters = keys.keys.filter { $0.hasPrefix("Key") }.sorted()
        let pool = letters.isEmpty ? keys.keys.sorted() : letters
        guard !pool.isEmpty else { return nil }
        let h = code.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return keys[pool[h % pool.count]]
    }

    public init(configData: Data) throws {
        guard let json = try? JSONSerialization.jsonObject(with: configData) as? [String: Any] else {
            throw SoundPackError.invalidJSON
        }
        id = json["id"] as? String
        author = (json["author"] as? String) ?? (json["m_author"] as? String)
        randomPitch = ((json["options"] as? [String: Any])?["random_pitch"] as? Bool) ?? false
        let version = json["config_version"].map { "\($0)" }

        if let defs = (json["definitions"] ?? json["defs"]) as? [String: Any] {
            if let version, let v = Double(version), v > 2 { throw SoundPackError.unsupportedVersion(version) }
            name = (json["name"] as? String) ?? "Untitled pack"
            keys = Self.parseV2(json, defs)
        } else if let defines = json["defines"] as? [String: Any] {
            name = (json["name"] as? String) ?? "Untitled pack"
            keys = Self.parseV1(json, defines)
        } else {
            throw SoundPackError.invalidJSON
        }
        if keys.isEmpty { throw SoundPackError.noKeys }
    }

    /// v2: `definitions: { "KeyA": { "timing": [[start, end], [start, end]], "audio_file"?: "a.wav" } }`
    private static func parseV2(_ json: [String: Any], _ defs: [String: Any]) -> [String: KeySound] {
        let mainFile = json["audio_file"] as? String
        var out: [String: KeySound] = [:]
        for (code, value) in defs {
            guard let def = value as? [String: Any], !code.hasPrefix("Mouse"),
                  let file = (def["audio_file"] as? String) ?? mainFile else { continue }
            let timing = (def["timing"] as? [[Any]])?.compactMap { pair -> (Double, Double)? in
                guard pair.count >= 2, let a = number(pair[0]), let b = number(pair[1]), b > a else { return nil }
                return (a, b)
            } ?? []
            switch timing.count {
            case 0 where def["audio_file"] != nil:
                // multi pack without timing: the key's whole file is its press sound.
                out[code] = KeySound(press: Segment(file: file, startMs: 0, endMs: nil), release: nil)
            case 1:
                out[code] = KeySound(press: Segment(file: file, startMs: timing[0].0, endMs: timing[0].1), release: nil)
            case 2:
                out[code] = KeySound(press: Segment(file: file, startMs: timing[0].0, endMs: timing[0].1),
                                     release: Segment(file: file, startMs: timing[1].0, endMs: timing[1].1))
            default:
                continue // Mechvibes plays nothing for 3+ segments; skip.
            }
        }
        return out
    }

    /// v1: `key_define_type: "single"`, `sound: "x.ogg"`, `defines: { "30": [startMs, durationMs] }`
    ///  or `key_define_type: "multi"`, `defines: { "30": "a.wav" }`. Keys are iohook keycodes.
    private static func parseV1(_ json: [String: Any], _ defines: [String: Any]) -> [String: KeySound] {
        let v1ToCode = Dictionary(KeyCodes.codeToV1.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a })
        let mainFile = json["sound"] as? String
        var out: [String: KeySound] = [:]
        for (raw, value) in defines {
            guard let n = Int(raw), let code = v1ToCode[n] else { continue }
            if let file = value as? String, !file.isEmpty {
                out[code] = KeySound(press: Segment(file: file, startMs: 0, endMs: nil), release: nil)
            } else if let arr = value as? [Any], arr.count >= 2, let file = mainFile,
                      let start = number(arr[0]), let dur = number(arr[1]), dur > 0 {
                out[code] = KeySound(press: Segment(file: file, startMs: start, endMs: start + dur), release: nil)
            }
        }
        return out
    }

    private static func number(_ x: Any) -> Double? {
        if let d = x as? Double { return d }
        if let i = x as? Int { return Double(i) }
        if let s = x as? String { return Double(s) }
        return nil
    }
}
