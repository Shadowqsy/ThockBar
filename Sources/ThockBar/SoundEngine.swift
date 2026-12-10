import AVFoundation
import OSLog
import ThockCore

/// Plays pre-rendered switch sounds with low latency through a small pool of player nodes.
/// The audio engine stops itself after a quiet period so the app idles at ~0% CPU.
final class SoundEngine {
    private struct Key: Hashable { let kind: KeyKind; let release: Bool }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0
    private var buffers: [Key: [AVAudioPCMBuffer]] = [:]
    private var idleTimer: Timer?

    private static let variants = 6
    private static let idleStopAfter: TimeInterval = 30

    var volume: Float = 0.8

    init() {
        for _ in 0..<8 {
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

    /// Renders all variants for a switch (a few ms of work, ~700 KB of audio).
    func load(_ recipe: SwitchRecipe) {
        var out: [Key: [AVAudioPCMBuffer]] = [:]
        for kind in KeyKind.allCases {
            for release in [false, true] {
                out[Key(kind: kind, release: release)] = (0..<Self.variants).compactMap { i in
                    makeBuffer(Synth.render(recipe, kind: kind, release: release, seed: UInt64(i + 1)))
                }
            }
        }
        buffers = out
    }

    func play(_ kind: KeyKind, release: Bool) {
        guard let buffer = buffers[Key(kind: kind, release: release)]?.randomElement() else {
            log.error("no buffer loaded")
            return
        }
        guard ensureRunning() else { return }

        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.speed.rate = Float.random(in: 0.97...1.03)
        voice.player.volume = volume * (release ? 0.4 : 1.0) * Float.random(in: 0.94...1.06)
        voice.player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !voice.player.isPlaying { voice.player.play() }
        scheduleIdleStop()
    }

    /// Press + release, for previewing a switch in the UI.
    func preview() {
        play(.normal, release: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in
            self?.play(.normal, release: true)
        }
    }

    func stop() {
        idleTimer?.invalidate()
        idleTimer = nil
        if engine.isRunning { engine.stop() }
    }

    private func ensureRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            try engine.start()
            log.notice("audio engine started, output=\(self.engine.outputNode.outputFormat(forBus: 0).description, privacy: .public)")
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

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        return buf
    }
}
