import Foundation
import Testing
@testable import ThockCore

private func pack(_ json: String) throws -> SoundPack {
    try SoundPack(configData: Data(json.utf8))
}

@Test func parsesV2SinglePackWithPressAndRelease() throws {
    let p = try pack("""
    {"config_version":"2","id":"x","name":"Test","author":"Me","definition_method":"single",
     "audio_file":"sound.ogg","options":{"random_pitch":true},
     "definitions":{"KeyA":{"timing":[[100,180],[180,260]]},"Space":{"timing":[[300,400]]},
                    "MouseLeft":{"timing":[[0,10]]}}}
    """)
    #expect(p.name == "Test")
    #expect(p.author == "Me")
    #expect(p.randomPitch)
    #expect(p.keys["KeyA"] == KeySound(press: Segment(file: "sound.ogg", startMs: 100, endMs: 180),
                                       release: Segment(file: "sound.ogg", startMs: 180, endMs: 260)))
    #expect(p.keys["Space"]?.release == nil)
    #expect(p.keys["MouseLeft"] == nil, "mouse sounds are ignored")
    #expect(p.audioFiles == ["sound.ogg"])
}

@Test func parsesV2MultiPack() throws {
    let p = try pack("""
    {"name":"Multi","definition_method":"multi",
     "defs":{"KeyA":{"audio_file":"a.wav"},"KeyB":{"audio_file":"b.wav","timing":[[0,50],[60,90]]}}}
    """)
    #expect(p.keys["KeyA"]?.press == Segment(file: "a.wav", startMs: 0, endMs: nil))
    #expect(p.keys["KeyB"]?.release == Segment(file: "b.wav", startMs: 60, endMs: 90))
}

@Test func parsesV1SingleAndMultiPacks() throws {
    let single = try pack("""
    {"id":"old","name":"Old","key_define_type":"single","sound":"s.ogg","defines":{"30":[1000,120],"57":[2000,150],"9999":[0,1]}}
    """)
    #expect(single.keys["KeyA"]?.press == Segment(file: "s.ogg", startMs: 1000, endMs: 1120))
    #expect(single.keys["Space"]?.press == Segment(file: "s.ogg", startMs: 2000, endMs: 2150))
    #expect(single.keys.count == 2, "unknown keycodes are skipped")

    let multi = try pack("""
    {"name":"OldMulti","key_define_type":"multi","defines":{"30":"a.wav","31":null,"57":"space.wav"}}
    """)
    #expect(multi.keys["KeyA"]?.press.file == "a.wav")
    #expect(multi.keys["KeyS"] == nil)
    #expect(multi.keys["Space"]?.press.file == "space.wav")
}

@Test func undefinedKeysFallBackToALetterSoundDeterministically() throws {
    let p = try pack("""
    {"name":"T","audio_file":"s.ogg","definitions":{"KeyA":{"timing":[[0,10]]},"KeyB":{"timing":[[10,20]]},"Enter":{"timing":[[20,30]]}}}
    """)
    #expect(p.sound(forCode: "Enter") == p.keys["Enter"])
    let f = p.sound(forCode: "F7")
    #expect(f == p.keys["KeyA"] || f == p.keys["KeyB"])
    #expect(p.sound(forCode: "F7") == f)
}

@Test func rejectsBrokenConfigs() {
    #expect(throws: SoundPackError.invalidJSON) { try pack("not json") }
    #expect(throws: SoundPackError.noKeys) { try pack(#"{"name":"E","audio_file":"s.ogg","definitions":{}}"#) }
    #expect(throws: SoundPackError.unsupportedVersion("3")) {
        try pack(#"{"config_version":"3","name":"E","audio_file":"s.ogg","definitions":{"KeyA":{"timing":[[0,1]]}}}"#)
    }
}

@Test func keycodeTablesCoverTheMainKeys() {
    for code in ["KeyA", "KeyZ", "Space", "Enter", "Backspace", "ShiftLeft", "Digit0", "Slash"] {
        #expect(KeyCodes.macToCode.values.contains(code), "\(code) missing from mac table")
        #expect(KeyCodes.codeToV1[code] != nil, "\(code) missing from v1 table")
    }
    #expect(KeyCodes.macToCode[49] == "Space")
    #expect(KeyCodes.macToCode[0] == "KeyA")
    #expect(Set(KeyCodes.macToCode.values).count == KeyCodes.macToCode.count, "no duplicate names")
}

import AVFoundation

@Test func everyBundledPackParsesAndItsTimingsFitTheAudio() throws {
    let packsDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../Resources/Packs").standardizedFileURL
    let folders = try FileManager.default.contentsOfDirectory(at: packsDir, includingPropertiesForKeys: nil)
        .filter { $0.hasDirectoryPath }
    #expect(folders.count == 11)
    for folder in folders {
        let pack = try SoundPack(configData: Data(contentsOf: folder.appendingPathComponent("config.json")))
        #expect(pack.keys.count >= 100, "\(folder.lastPathComponent): only \(pack.keys.count) keys")
        #expect(pack.keys["Space"] != nil && pack.keys["KeyA"] != nil && pack.keys["Enter"] != nil)
        for file in pack.audioFiles {
            let audio = try AVAudioFile(forReading: folder.appendingPathComponent(file))
            let durationMs = Double(audio.length) / audio.processingFormat.sampleRate * 1000
            let latest = pack.keys.values.flatMap { [$0.press.endMs, $0.release?.endMs] }.compactMap { $0 }.max() ?? 0
            #expect(latest <= durationMs + 1, "\(folder.lastPathComponent): timing \(latest) ms past audio end \(durationMs) ms")
        }
    }
}
