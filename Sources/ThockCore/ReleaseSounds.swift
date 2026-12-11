import Foundation

/// Gives every key a release sound, even in packs that only recorded presses.
public enum ReleaseSounds {
    /// Many community packs record a quick tap as one "press" clip, so the key's real release
    /// sits inside it ~80-120 ms after the press. Finds that second hit and returns the sample
    /// index to split at (the quietest point between the two hits), or nil if there is none.
    ///
    /// A second hit must reach 25% of the press peak and start at least 40 ms after it.
    public static func splitPoint(_ s: [Float], sampleRate: Double) -> Int? {
        let w = max(1, Int(0.003 * sampleRate)) // 3 ms envelope steps
        guard s.count > w * 4 else { return nil }
        var env: [Float] = []
        var i = 0
        while i + w <= s.count {
            var m: Float = 0
            for k in i..<(i + w) { m = max(m, abs(s[k])) }
            env.append(m)
            i += w
        }
        guard let peak = env.max(), peak > 0, let peakAt = env.firstIndex(of: peak) else { return nil }
        let minGap = Int((0.040 * sampleRate) / Double(w))
        guard peakAt + minGap < env.count else { return nil }
        let tail = env[(peakAt + minGap)...]
        guard let second = tail.max(), second >= peak * 0.25, let secondAt = tail.firstIndex(of: second) else { return nil }
        // Split at the quietest step between the two hits, so the release keeps its attack.
        let between = env[peakAt...secondAt]
        guard let quietAt = between.indices.min(by: { env[$0] < env[$1] }) else { return nil }
        return quietAt * w
    }

    /// Fallback for packs with no recorded releases at all: derive the upstroke from the
    /// press itself. A real release is a softer, shorter, brighter version of the press (in
    /// the Cherry MX recordings: ~0.15-0.55x the press level, similar length, brighter), so:
    /// high-pass away the bottom-out thock, keep the first 60 ms, and scale to ~0.3x the level.
    public static func derive(fromPress press: [Float], sampleRate: Double) -> [Float] {
        guard let peak = press.map({ abs($0) }).max(), peak > 0 else { return [] }
        let onset = max(0, (press.firstIndex { abs($0) > peak * 0.1 } ?? 0) - Int(0.001 * sampleRate))
        let length = min(press.count - onset, Int(0.060 * sampleRate))
        guard length > 0 else { return [] }
        let slice = Array(press[onset..<(onset + length)])

        // 2nd-order high-pass at 600 Hz (RBJ).
        let w0 = 2 * Double.pi * 600 / sampleRate, alpha = sin(w0) / (2 * 0.707), c = cos(w0)
        let a0 = 1 + alpha
        let b0 = (1 + c) / 2 / a0, b1 = -(1 + c) / a0, b2 = (1 + c) / 2 / a0
        let a1 = -2 * c / a0, a2 = (1 - alpha) / a0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        var out = slice.map { xf -> Double in
            let x = Double(xf)
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            return y
        }
        let rms = { (v: [Double]) in sqrt(v.reduce(0) { $0 + $1 * $1 } / Double(max(1, v.count))) }
        let pressRMS = rms(slice.map(Double.init)), outRMS = rms(out)
        let gain = outRMS > 0 ? 0.3 * pressRMS / outRMS : 0
        let fade = min(out.count, Int(0.015 * sampleRate))
        for k in 0..<fade { out[out.count - 1 - k] *= Double(k) / Double(fade) }
        return out.map { Float($0 * gain) }
    }
}
