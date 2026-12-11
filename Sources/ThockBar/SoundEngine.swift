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
        var cache: [Segment: AVAudioPCMBuffer] = [:]
        func buffer(_ seg: Segment) -> AVAudioPCMBuffer? {
            if let b = cache[seg] { return b }
            guard let samples = audio[seg.file] else { return nil }
            let a = max(0, Int(seg.startMs / 1000 * format.sampleRate))
            let b = min(samples.count, seg.endMs.map { Int($0 / 1000 * format.sampleRate) } ?? samples.count)
            guard b > a, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(b - a)) else { return nil }
            buf.frameLength = AVAudioFrameCount(b - a)
            let out = buf.floatChannelData![0]
            for i in 0..<(b - a) { out[i] = samples[a + i] }
            // Short fades so slices never click.
            let n = b - a, fin = min(n, 24), fout = min(n, 144)
            for i in 0..<fin { out[i] *= Float(i) / Float(fin) }
            for k in 0..<fout { out[n - 1 - k] *= Float(k) / Float(fout) }
            cache[seg] = buf
            return buf
        }
        var sounds: [String: Sounds] = [:]
        for (code, ks) in pack.keys {
            guard let press = buffer(ks.press) else { continue }
            sounds[code] = Sounds(press: press, release: ks.release.flatMap(buffer))
        }
        if sounds.isEmpty { throw SoundPackError.noKeys }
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
