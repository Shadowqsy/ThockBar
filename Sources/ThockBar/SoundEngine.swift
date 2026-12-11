import AVFoundation
import OSLog
import ThockCore

/// Plays recorded keystrokes from a sound pack with low latency through a small pool of player
/// nodes. The audio engine stops itself after a quiet period so the app idles at ~0% CPU.
final class SoundEngine {
    private struct Sounds { let press: AVAudioPCMBuffer; let release: AVAudioPCMBuffer? }

    private let engine = AVAudioEngine()
    private static let sampleRate = 48_000.0
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundEngine.sampleRate, channels: 1)!
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var pack: SoundPack?
    private var sounds: [String: Sounds] = [:]
    private var fallback: [String: Sounds] = [:]
    private var idleTimer: Timer?
    private var loadGeneration = 0

    private static let idleStopAfter: TimeInterval = 30

    var volume: Float = 0.8

    init() {
        for _ in 0..<12 {
            let player = AVAudioPlayerNode()
            let speed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(speed)
            engine.connect(player, to: speed, format: format)
            engine.connect(speed, to: engine.mainMixerNode, format: format)
            voices.append((player, speed))
        }
        engine.prepare()
    }

    /// Decodes a pack in the background and switches to it when ready.
    func load(folder: URL, completion: @escaping (Result<String, Error>) -> Void) {
        loadGeneration += 1
        let generation = loadGeneration
        let format = self.format
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Self.decode(folder: folder, format: format) }
            DispatchQueue.main.async { [weak self] in
                guard let self, generation == self.loadGeneration else { return }
                switch result {
                case .success(let (pack, sounds)):
                    self.pack = pack
                    self.sounds = sounds
                    self.fallback = [:]
                    log.notice("loaded pack \(pack.name, privacy: .public): \(sounds.count, privacy: .public) keys")
                    completion(.success(pack.name))
                case .failure(let error):
                    log.error("pack load failed: \(error.localizedDescription, privacy: .public)")
                    completion(.failure(error))
                }
            }
        }
    }

    func play(keycode: Int64, down: Bool) {
        guard let pack else { return }
        let code = KeyCodes.macToCode[keycode] ?? "Unknown\(keycode)"
        let entry: Sounds?
        if let s = sounds[code] {
            entry = s
        } else if let s = fallback[code] {
            entry = s
        } else if let ks = pack.sound(forCode: code), let match = sounds.first(where: { pack.keys[$0.key] == ks })?.value {
            fallback[code] = match
            entry = match
        } else {
            entry = nil
        }
        guard let entry, let buffer = down ? entry.press : entry.release else { return }
        schedule(buffer, randomPitch: pack.randomPitch)
    }

    /// A press and release of a letter key, for previewing a pack in the UI.
    func preview() {
        play(keycode: 0, down: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.play(keycode: 0, down: false)
        }
    }

    func stop() {
        idleTimer?.invalidate()
        idleTimer = nil
        if engine.isRunning { engine.stop() }
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, randomPitch: Bool) {
        guard ensureRunning() else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.speed.rate = randomPitch ? Float.random(in: 0.96...1.04) : 1
        voice.player.volume = volume * Float.random(in: 0.95...1.0)
        voice.player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !voice.player.isPlaying { voice.player.play() }
        scheduleIdleStop()
    }

    private func ensureRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            try engine.start()
            log.notice("audio engine started")
            return true
        } catch {
            log.error("audio engine failed to start: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func scheduleIdleStop() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleStopAfter, repeats: false) { [weak self] _ in
            self?.stop()
        }
    }

    // MARK: - Decoding

    private static func decode(folder: URL, format: AVAudioFormat) throws -> (SoundPack, [String: Sounds]) {
        let pack = try SoundPack(configData: Data(contentsOf: folder.appendingPathComponent("config.json")))
        var audio: [String: [Float]] = [:]
        for file in pack.audioFiles {
            audio[file] = try decodeFile(folder.appendingPathComponent(file), to: format)
        }
        let rate = format.sampleRate
        func samples(_ seg: Segment) -> [Float]? {
            guard let all = audio[seg.file] else { return nil }
            let a = max(0, Int(seg.startMs / 1000 * rate))
            let b = min(all.count, seg.endMs.map { Int($0 / 1000 * rate) } ?? all.count)
            return b > a ? Array(all[a..<b]) : nil
        }
        // Even out loudness between packs: one gain per pack, from its typical press.
        let pressClips = Set(pack.keys.values.map(\.press)).compactMap(samples)
            .map { ReleaseSounds.separate($0, sampleRate: rate).press }
        let gain = Loudness.packGain(presses: pressClips, sampleRate: rate)
        func makeBuffer(_ raw: [Float]) -> AVAudioPCMBuffer? {
            let x = Loudness.apply(gain, to: raw)
            guard !x.isEmpty, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(x.count)) else { return nil }
            buf.frameLength = AVAudioFrameCount(x.count)
            let out = buf.floatChannelData![0]
            // Short fades so slices never click.
            let n = x.count, fin = min(n, 24), fout = min(n, 144)
            for i in 0..<n { out[i] = x[i] }
            for i in 0..<fin { out[i] *= Float(i) / Float(fin) }
            for k in 0..<fout { out[n - 1 - k] *= Float(k) / Float(fout) }
            return buf
        }

        // 1. Press and release per distinct press clip. A recorded release is used as is;
        //    otherwise a release hiding inside the press clip (a recorded tap) is split out.
        struct Clip { let press: AVAudioPCMBuffer; let release: AVAudioPCMBuffer?; let pressSamples: [Float] }
        var clips: [Segment: Clip] = [:]
        var releaseCache: [Segment: AVAudioPCMBuffer] = [:]
        var sounds: [String: Sounds] = [:]
        var needRelease: [(code: String, pressSamples: [Float], press: AVAudioPCMBuffer)] = []
        var realReleases: [AVAudioPCMBuffer] = []
        var splitCount = 0
        for code in pack.keys.keys.sorted() {
            let ks = pack.keys[code]!
            let clip: Clip
            if let c = clips[ks.press] {
                clip = c
            } else {
                guard let x = samples(ks.press) else { continue }
                // Always cut a second hit off the press; it becomes the release only if the
                // key has no recorded one (otherwise key-up would play a second release).
                let parts = ReleaseSounds.separate(x, sampleRate: rate)
                guard let p = makeBuffer(parts.press) else { continue }
                let r = parts.release.flatMap(makeBuffer)
                if parts.release != nil { splitCount += 1 }
                if let r, ks.release == nil { realReleases.append(r) }
                clip = Clip(press: p, release: r, pressSamples: parts.press)
                clips[ks.press] = clip
            }
            var release = clip.release
            if let seg = ks.release {
                if let r = releaseCache[seg] { release = r }
                else if let x = samples(seg), let r = makeBuffer(ReleaseSounds.trimToFirstHit(x, sampleRate: rate)) { releaseCache[seg] = r; realReleases.append(r); release = r }
            }
            if let release {
                sounds[code] = Sounds(press: clip.press, release: release)
            } else {
                needRelease.append((code, clip.pressSamples, clip.press))
            }
        }

        // 2. Keys still without a release borrow a real one recorded on the same keyboard;
        //    only a pack with no recorded releases at all gets ones derived from its presses.
        var derivedCount = 0
        for (code, pressSamples, press) in needRelease {
            let release: AVAudioPCMBuffer?
            if !realReleases.isEmpty {
                let h = code.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
                release = realReleases[h % realReleases.count]
            } else {
                release = makeBuffer(ReleaseSounds.derive(fromPress: pressSamples, sampleRate: rate))
                derivedCount += 1
            }
            sounds[code] = Sounds(press: press, release: release)
        }
        if sounds.isEmpty { throw SoundPackError.noKeys }
        log.notice("gain \(String(format: "%.2f", gain), privacy: .public)x; releases: \(releaseCache.count, privacy: .public) recorded, \(splitCount, privacy: .public) split from taps, \(needRelease.count - derivedCount, privacy: .public) keys borrowed, \(derivedCount, privacy: .public) derived")
        return (pack, sounds)
    }

    /// Decodes any supported audio file (OGG, WAV, MP3, FLAC, M4A) to mono float at `format`'s rate.
    private static func decodeFile(_ url: URL, to format: AVAudioFormat) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let inFormat = file.processingFormat
        guard let inBuf = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return [] }
        try file.read(into: inBuf)
        guard let converter = AVAudioConverter(from: inFormat, to: format) else { return [] }
        converter.downmix = true // mix stereo to mono instead of keeping only the left channel
        let ratio = format.sampleRate / inFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(inBuf.frameLength) * ratio) + 4096
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return [] }
        var fed = false
        var error: NSError?
        converter.convert(to: outBuf, error: &error) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return inBuf
        }
        if let error { throw error }
        return Array(UnsafeBufferPointer(start: outBuf.floatChannelData![0], count: Int(outBuf.frameLength)))
    }
}
