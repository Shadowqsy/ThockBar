import Foundation

/// Gives every key a release sound, even in packs that only recorded presses.
public enum ReleaseSounds {
    /// Many community packs record a quick tap as one "press" clip, so the key's real release
    /// sits inside it ~80-120 ms after the press; some clips also catch the next keystroke.
    /// Finds the first later hit and returns the sample index to cut at (the quietest point
    /// before it), or nil if the clip holds a single hit.
    ///
    /// A later hit must start more than 30 ms after the main peak (a fast tap's release comes
    /// 33 ms or later; anything sooner is the same keystroke), reach 15% of it (real releases are
    /// often only 15-20% as loud; clean single clips stay under ~7%), and rise out of a dip
    /// below 40% of its level, so a sound's own decaying ring never counts as a second hit.
    ///
    /// The main hit is the first one reaching 30% of the loudest, moved to any louder hit within
    /// 30 ms of it: a small first contact before the bottom-out is the same keystroke, while a
    /// release or a following keystroke comes later and can be louder.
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
        guard let loudest = env.max(), loudest > 0 else { return nil }
        var peakAt = env.firstIndex(of: loudest)!
        if let onset = env.firstIndex(where: { $0 >= loudest * 0.3 }) {
            let window = onset..<min(env.count, onset + Int((0.015 * sampleRate) / Double(w)) + 1)
            peakAt = window.max { env[$0] < env[$1] }!
        }
        // A louder sound within 30 ms is the same keystroke (contact, then bottom-out). Between
        // 30 and 45 ms it still is if the first sound is a quiet contact (Cherry: 35-59% of the
        // bottom-out); a press nearly as loud as what follows is a fast tap, and what follows is
        // its release (on some boards as loud as the press, from 33 ms on).
        let sameStroke = Int((0.030 * sampleRate) / Double(w))
        let contactReach = Int((0.045 * sampleRate) / Double(w))
        func louderAhead(within steps: Int) -> Int? {
            let ahead = (peakAt + 1)..<min(env.count, peakAt + steps + 1)
            guard let i = ahead.max(by: { env[$0] < env[$1] }), env[i] > env[peakAt] else { return nil }
            return i
        }
        while true {
            if let i = louderAhead(within: sameStroke) { peakAt = i; continue }
            if let i = louderAhead(within: contactReach), env[peakAt] < env[i] * 0.65 { peakAt = i; continue }
            break
        }
        let peak = env[peakAt]
        let minGap = sameStroke + 1
        // A later hit must rise out of its own silence: between it and the last sound at least
        // as loud there must be a dip below 40% of it. The ripples of a decaying ring don't.
        for j in (peakAt + minGap)..<max(peakAt + minGap, env.count) where env[j] >= peak * 0.15 {
            var k = j - 1, quietAt = j
            while k > peakAt, env[k] < env[j] {
                if env[k] < env[quietAt] { quietAt = k }
                k -= 1
            }
            if quietAt < j, env[quietAt] < env[j] * 0.4 { return quietAt * w }
        }
        return nil
    }

    /// Splits a press clip into its press and, if the clip holds one, the release recorded
    /// after it. Both parts keep only their first hit, so a key never sounds twice.
    public static func separate(_ s: [Float], sampleRate: Double) -> (press: [Float], release: [Float]?) {
        guard let cut = splitPoint(s, sampleRate: sampleRate) else { return (s, nil) }
        let tail = trimToFirstHit(Array(s[cut...]), sampleRate: sampleRate)
        return (Array(s[..<cut]), tail.isEmpty ? nil : tail)
    }

    /// Drops anything after a clip's first hit (e.g. the next keystroke bleeding in).
    public static func trimToFirstHit(_ s: [Float], sampleRate: Double) -> [Float] {
        guard let cut = splitPoint(s, sampleRate: sampleRate) else { return s }
        return Array(s[..<cut])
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
