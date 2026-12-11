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

// MARK: - Release sounds

/// A decaying noise "hit" starting at `at` seconds.
private func hit(_ s: inout [Float], at: Double, level: Float, rate: Double = 48_000) {
    var g = SystemRandomNumberGenerator()
    let start = Int(at * rate)
    for i in start..<min(s.count, start + Int(0.03 * rate)) {
        s[i] += level * Float.random(in: -1...1, using: &g) * exp(-Float(i - start) / Float(0.005 * rate))
    }
}

@Test func findsTheReleaseInsideATapClip() throws {
    var clip = [Float](repeating: 0, count: Int(0.2 * 48_000))
    hit(&clip, at: 0.005, level: 1.0)   // press
    hit(&clip, at: 0.095, level: 0.4)   // release, 90 ms later
    let split = try #require(ReleaseSounds.splitPoint(clip, sampleRate: 48_000))
    let ms = Double(split) / 48
    #expect(ms > 30 && ms < 95, "split at \(ms) ms should fall between the two hits")
}

@Test func doesNotSplitASinglePressClip() {
    var clip = [Float](repeating: 0, count: Int(0.2 * 48_000))
    hit(&clip, at: 0.005, level: 1.0)
    hit(&clip, at: 0.090, level: 0.05)  // faint rattle, below the 15% threshold
    #expect(ReleaseSounds.splitPoint(clip, sampleRate: 48_000) == nil)
}

@Test func derivedReleaseIsShorterAndQuieterThanThePress() {
    var press = [Float](repeating: 0, count: Int(0.15 * 48_000))
    hit(&press, at: 0.002, level: 1.0)
    let release = ReleaseSounds.derive(fromPress: press, sampleRate: 48_000)
    let rms = { (v: [Float]) in sqrt(v.reduce(0) { $0 + Double($1 * $1) } / Double(v.count)) }
    #expect(!release.isEmpty && release.count <= Int(0.06 * 48_000))
    let ratio = rms(release) / rms(Array(press.prefix(release.count)))
    #expect(ratio > 0.2 && ratio < 0.4, "release level \(ratio)x of press")
}

@Test func properlySplitBundledClipsAreNotSplitAgain() throws {
    // The bundled Cherry MX pack already has separate press and release clips.
    let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../Resources/Packs/cherrymx-black-pbt").standardizedFileURL
    let pack = try SoundPack(configData: Data(contentsOf: folder.appendingPathComponent("config.json")))
    let file = try AVAudioFile(forReading: folder.appendingPathComponent("sound.m4a"))
    let buf = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buf)
    let samples = Array(UnsafeBufferPointer(start: buf.floatChannelData![0], count: Int(buf.frameLength)))
    let rate = file.processingFormat.sampleRate
    var split = 0
    for ks in Set(pack.keys.values.map(\.press)) {
        let a = Int(ks.startMs / 1000 * rate), b = min(samples.count, Int(ks.endMs! / 1000 * rate))
        if ReleaseSounds.splitPoint(Array(samples[a..<b]), sampleRate: rate) != nil { split += 1 }
    }
    #expect(split == 0, "\(split) clean press clips were wrongly split")
}

@Test func aQuietReleaseInsideThePressIsStillSplitOff() throws {
    // Releases are often only 15-20% as loud as the press; leaving them in means a double sound.
    var clip = [Float](repeating: 0, count: Int(0.2 * 48_000))
    hit(&clip, at: 0.005, level: 1.0)
    hit(&clip, at: 0.090, level: 0.18)
    let parts = ReleaseSounds.separate(clip, sampleRate: 48_000)
    let release = try #require(parts.release)
    #expect(Double(parts.press.count) / 48 < 90, "press must end before the release hit")
    #expect(ReleaseSounds.splitPoint(parts.press, sampleRate: 48_000) == nil, "press has one hit")
    #expect(ReleaseSounds.splitPoint(release, sampleRate: 48_000) == nil, "release has one hit")
}

@Test func strayHitsAfterTheReleaseAreTrimmed() {
    // Press, release, then the next keystroke bleeding into the clip.
    var clip = [Float](repeating: 0, count: Int(0.3 * 48_000))
    hit(&clip, at: 0.005, level: 1.0)
    hit(&clip, at: 0.090, level: 0.4)
    hit(&clip, at: 0.200, level: 0.9)
    let parts = ReleaseSounds.separate(clip, sampleRate: 48_000)
    #expect(parts.release.map { ReleaseSounds.splitPoint($0, sampleRate: 48_000) == nil } == true)
    #expect(Double(parts.press.count + (parts.release?.count ?? 0)) / 48 < 200)
}

@Test func trimKeepsOnlyTheFirstHitOfARecordedRelease() {
    var clip = [Float](repeating: 0, count: Int(0.2 * 48_000))
    hit(&clip, at: 0.003, level: 0.5)
    hit(&clip, at: 0.080, level: 0.3)
    let trimmed = ReleaseSounds.trimToFirstHit(clip, sampleRate: 48_000)
    #expect(Double(trimmed.count) / 48 < 80)
    #expect(ReleaseSounds.splitPoint(trimmed, sampleRate: 48_000) == nil)
}

@Test func aRingingThockIsNotCutShort() {
    // A long thock whose decay wobbles up and down is one hit, not several.
    let rate = 48_000.0
    var clip = [Float](repeating: 0, count: Int(0.1 * rate))
    for i in clip.indices {
        let t = Double(i) / rate
        clip[i] = Float(exp(-t / 0.025) * (0.7 + 0.3 * sin(2 * .pi * 40 * t)) * sin(2 * .pi * 180 * t))
    }
    #expect(ReleaseSounds.splitPoint(clip, sampleRate: rate) == nil)
}

@Test func aFastTapsLoudReleaseIsSplitOff() throws {
    // Some boards' upstroke is as loud as the press, ~33-40 ms later in a fast tap.
    var clip = [Float](repeating: 0, count: Int(0.12 * 48_000))
    hit(&clip, at: 0.010, level: 0.9)
    hit(&clip, at: 0.045, level: 1.0)   // release, 35 ms later and slightly louder
    let parts = ReleaseSounds.separate(clip, sampleRate: 48_000)
    #expect(parts.release != nil, "the release must not stay inside the press")
    #expect(Double(parts.press.count) / 48 < 45)
}

@Test func aContactSoundBeforeTheBottomOutStaysWithThePress() {
    // A small contact up to 30 ms before the louder bottom-out is the same keystroke.
    var clip = [Float](repeating: 0, count: Int(0.12 * 48_000))
    hit(&clip, at: 0.005, level: 0.6)
    hit(&clip, at: 0.030, level: 1.0)   // bottom-out, 25 ms later
    #expect(ReleaseSounds.splitPoint(clip, sampleRate: 48_000) == nil)
}

@Test func aQuietContactUpTo45msBeforeTheBottomOutStaysWithThePress() {
    // Cherry recordings: a contact at 35-59% of the bottom-out, up to ~39 ms before it.
    var clip = [Float](repeating: 0, count: Int(0.12 * 48_000))
    hit(&clip, at: 0.005, level: 0.45)
    hit(&clip, at: 0.043, level: 1.0)   // bottom-out, 38 ms later
    #expect(ReleaseSounds.splitPoint(clip, sampleRate: 48_000) == nil)
}

// MARK: - Loudness

@Test func quietAndLoudPacksEndUpEquallyLoud() {
    var press = [Float](repeating: 0, count: Int(0.1 * 48_000))
    hit(&press, at: 0.005, level: 0.3)
    let quiet = press.map { $0 * 0.1 }, loud = press.map { $0 * 1.5 }   // 23.5 dB apart
    let lq = Loudness.strike(Loudness.apply(Loudness.packGain(presses: [quiet], sampleRate: 48_000), to: quiet), sampleRate: 48_000)
    let ll = Loudness.strike(Loudness.apply(Loudness.packGain(presses: [loud], sampleRate: 48_000), to: loud), sampleRate: 48_000)
    #expect(abs(lq - ll) / ll < 0.05, "quiet \(lq) vs loud \(ll)")
    #expect(abs(ll - Loudness.target) / Loudness.target < 0.05)
}

@Test func normalizingNeverClips() {
    // A spiky clip: low average level but a sharp peak.
    var press = [Float](repeating: 0, count: Int(0.1 * 48_000))
    press[2_000] = 0.6
    hit(&press, at: 0.005, level: 0.02)
    let g = Loudness.packGain(presses: [press], sampleRate: 48_000)
    #expect(g > 1)
    #expect(Loudness.apply(g, to: press).map(abs).max()! <= 0.951)
}

@Test func oneLoudClipDoesNotHoldThePackBack() {
    var press = [Float](repeating: 0, count: Int(0.1 * 48_000))
    hit(&press, at: 0.005, level: 0.05)
    var stray = [Float](repeating: 0, count: Int(0.1 * 48_000))
    hit(&stray, at: 0.005, level: 1.0)
    let g = Loudness.packGain(presses: [press, press, press, stray], sampleRate: 48_000)
    let normal = Loudness.strike(Loudness.apply(g, to: press), sampleRate: 48_000)
    #expect(abs(normal - Loudness.target) / Loudness.target < 0.05)
    #expect(Loudness.apply(g, to: stray).map(abs).max()! <= 0.951)
}

@Test func nearSilentPacksAreNotBlownUp() {
    var press = [Float](repeating: 0, count: Int(0.1 * 48_000))
    hit(&press, at: 0.005, level: 0.0001)
    #expect(Loudness.packGain(presses: [press], sampleRate: 48_000) <= 20)
}
