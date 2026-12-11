import Foundation

/// Evens out loudness between packs, which were recorded at very different levels.
public enum Loudness {
    /// How loud a keystroke is: RMS of its first 50 ms from the onset, where the ear judges it.
    public static func strike(_ s: [Float], sampleRate: Double) -> Float {
        guard let peak = s.lazy.map(abs).max(), peak > 0 else { return 0 }
        let onset = s.firstIndex { abs($0) >= peak * 0.1 } ?? 0
        let end = min(s.count, onset + Int(0.050 * sampleRate))
        var sum: Double = 0
        for i in onset..<end { sum += Double(s[i] * s[i]) }
        return Float(sqrt(sum / Double(max(1, end - onset))))
    }

    /// Typical keystroke level the packs are brought to: -28 dBFS, where the bundled Cherry MX
    /// recordings already sit. Keystrokes peak 15-20 dB above this, so higher targets force
    /// many clips to be turned down individually (at -28 dBFS: under 2% of 3,600 clips).
    public static let target: Float = 0.035

    /// One gain for a whole pack, so its keys keep their balance (press vs release, Space vs
    /// letters): brings the median press to `target`. Bounded to 1/8x-20x (packs on Mechvibes
    /// range over ~36 dB) so a near-silent pack isn't blown up into noise.
    public static func packGain(presses: [[Float]], sampleRate: Double) -> Float {
        let levels = presses.map { strike($0, sampleRate: sampleRate) }.filter { $0 > 0 }.sorted()
        guard !levels.isEmpty else { return 1 }
        return min(max(target / levels[levels.count / 2], 0.125), 20)
    }

    /// Applies the pack gain to one clip. Only a clip that would then pass 0.95 is turned down
    /// to fit, so one stray loud clip can't hold the whole pack back, and nothing distorts.
    public static func apply(_ gain: Float, to clip: [Float]) -> [Float] {
        let peak = clip.lazy.map(abs).max() ?? 0
        let g = peak * gain > 0.95 ? 0.95 / peak : gain
        return clip.map { $0 * g }
    }
}
