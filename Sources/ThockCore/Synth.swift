import Foundation

/// Which physical kind of key was hit. Stabilized keys (space, return, …) sound deeper.
public enum KeyKind: Sendable, Hashable, CaseIterable {
    case normal
    case stabilized
}

/// Tunable parameters describing how a switch sounds.
public struct SynthParams: Sendable {
    /// Fundamental of the bottom-out "body" resonance (Hz). Low = thocky, high = clacky.
    public var pitch: Double
    /// Decay time constant of the body resonance (s). Longer = fuller/creamier.
    public var decay: Double
    /// Center frequency of the impact tick (Hz). Higher = brighter, marblier.
    public var tickFreq: Double
    /// Loudness of the impact tick relative to the body.
    public var tickLevel: Double
    /// Low-pass cutoff of the housing noise (Hz). Low = muffled/creamy.
    public var noiseCutoff: Double
    /// Loudness of the housing noise.
    public var noiseLevel: Double
    /// Tactile bump loudness (0 = linear).
    public var bumpLevel: Double
    /// Time between bump and bottom-out (s).
    public var bumpLead: Double
    /// Click-jacket / click-bar loudness (0 = not clicky).
    public var clickLevel: Double
    /// Click center frequency (Hz).
    public var clickFreq: Double
    /// Spring ping loudness (unlubed springs ring a little).
    public var pingLevel: Double
    /// Spring ping frequency (Hz).
    public var pingFreq: Double
    /// Sharpness of the body resonances. Low (1-3) = broad, noisy thud like real switches;
    /// high = pitched ringing (sounds like water drops).
    public var bodyQ: Double

    public init(
        pitch: Double, decay: Double,
        tickFreq: Double, tickLevel: Double,
        noiseCutoff: Double, noiseLevel: Double,
        bumpLevel: Double = 0, bumpLead: Double = 0,
        clickLevel: Double = 0, clickFreq: Double = 4000,
        pingLevel: Double = 0, pingFreq: Double = 5000,
        bodyQ: Double = 2
    ) {
        self.pitch = pitch; self.decay = decay
        self.tickFreq = tickFreq; self.tickLevel = tickLevel
        self.noiseCutoff = noiseCutoff; self.noiseLevel = noiseLevel
        self.bumpLevel = bumpLevel; self.bumpLead = bumpLead
        self.clickLevel = clickLevel; self.clickFreq = clickFreq
        self.pingLevel = pingLevel; self.pingFreq = pingFreq
        self.bodyQ = bodyQ
    }
}

/// Procedural keyboard-switch sound synthesizer. Pure and deterministic for a given seed.
public enum Synth {
    public static let sampleRate: Double = 48_000

    /// Renders one keystroke sound as mono float samples, peak-normalized to about -3 dBFS.
    public static func render(_ recipe: SwitchRecipe, kind: KeyKind, release: Bool, seed: UInt64) -> [Float] {
        let p = recipe.params
        var rng = SplitMix64(seed: seed &+ fnv1a(recipe.id) &+ (release ? 0x9E37 : 0) &+ (kind == .stabilized ? 0x79B9 : 0))

        let duration = release ? 0.09 : 0.14
        var out = [Double](repeating: 0, count: Int(duration * sampleRate))

        var pitch = p.pitch * jitter(0.04, &rng)
        var decay = p.decay * jitter(0.08, &rng)
        var tickF = p.tickFreq * jitter(0.06, &rng)
        var tickL = p.tickLevel * jitter(0.10, &rng)
        var noiseC = p.noiseCutoff * jitter(0.05, &rng)
        var noiseL = p.noiseLevel * jitter(0.10, &rng)
        var bumpL = p.bumpLevel
        var clickL = p.clickLevel
        var pingL = p.pingLevel

        if kind == .stabilized {
            // Bigger keycap + stabilizer wires: lower, longer ring.
            pitch *= 0.9; decay *= 1.5; noiseC *= 0.9; tickF *= 0.85
        }
        if release {
            // Top-out: stem hits the housing top. Lighter and shorter, a little brighter; no
            // big pitch jump (that made every keystroke go "thock...plink").
            pitch *= 1.15; decay *= 0.6; tickF *= 1.3; tickL *= 1.1
            noiseL *= 0.6; bumpL = 0; clickL *= 0.6; pingL *= 0.5
        }

        var t0 = 0.0005 // bottom-out time (s)

        if clickL > 0 {
            addClick(&out, at: t0, freq: p.clickFreq * jitter(0.03, &rng), level: clickL, rng: &rng)
            t0 += (release ? 0.004 : 0.007) * jitter(0.1, &rng)
        }
        if bumpL > 0 {
            addBump(&out, at: t0, pitch: pitch, cutoff: kind == .stabilized ? 840 : 1200, level: bumpL, rng: &rng)
            t0 += p.bumpLead * jitter(0.1, &rng)
        }

        // Bottom-out body: the impact excites broad resonances of keycap, plate and case. Driven
        // by a short noise burst through low-Q filters, so it thuds instead of ringing a pitch.
        let ratios: [Double] = [1, 1.83, 3.07, 4.6]
        let amps: [Double] = [1, 0.75, 0.5, 0.3]
        var formants: [(Biquad, Double)] = ratios.indices.map { i in
            let f = pitch * ratios[i] * jitter(0.03, &rng)
            // Normalize for bandwidth so `amps` set loudness regardless of Q and frequency.
            let g = amps[i] * jitter(0.15, &rng) * sqrt(p.bodyQ * sampleRate / (Double.pi * min(f, sampleRate * 0.45)))
            return (Biquad.bandpass(freq: f, q: p.bodyQ), g * 0.35)
        }
        do {
            let start = Int(t0 * sampleRate)
            let attack = 0.0003 * sampleRate
            for i in start..<out.count {
                let n = Double(i - start)
                let env = exp(-n / (decay * sampleRate)) * (1 - exp(-n / attack))
                if env < 1e-5 && n > attack { break }
                let x = Double.random(in: -1...1, using: &rng) * env
                for k in formants.indices { out[i] += formants[k].1 * formants[k].0.process(x) }
            }
        }
        // Impact tick: broadband plastic-on-plastic snap. Mostly an impulse so every variant has
        // the same tonal balance, plus a little noise for texture. The impulse amplitude (2.4)
        // matches the energy of a 0.9 ms noise burst, so the tick's overall loudness is unchanged.
        addImpulse(&out, at: t0, freq: tickF, q: 0.7, level: tickL * 15 * 2.4)
        var bp = Biquad.bandpass(freq: tickF, q: 0.7)
        addNoise(&out, at: t0, decay: 0.0009, level: tickL * 15 * 0.45, filter: &bp, rng: &rng)
        // Housing noise.
        var housing = Biquad.bandpass(freq: sqrt(400 * noiseC), q: 0.5)
        addNoise(&out, at: t0, decay: decay * 0.6, level: noiseL * 3, filter: &housing, rng: &rng)
        // Spring ping.
        if pingL > 0 {
            addSine(&out, at: t0, freq: p.pingFreq * jitter(0.01, &rng), decay: 0.04, level: pingL, phase: 0)
        }
        if kind == .stabilized {
            // Long keycap + stabilizer housings bottoming out: a soft, broad low thump.
            var thump = Biquad.bandpass(freq: pitch * 0.55, q: 1.5)
            addNoise(&out, at: t0, decay: decay, level: 0.9, filter: &thump, rng: &rng)
            // Stabilizer wire rattle.
            var r1 = Biquad.bandpass(freq: 2600, q: 3)
            addNoise(&out, at: t0 + 0.011 * jitter(0.2, &rng), decay: 0.002, level: 0.8, filter: &r1, rng: &rng)
            var r2 = Biquad.bandpass(freq: 1900, q: 3)
            addNoise(&out, at: t0 + 0.021 * jitter(0.2, &rng), decay: 0.0025, level: 0.45, filter: &r2, rng: &rng)
        }

        applyFades(&out)
        return normalize(out, peak: 0.7)
    }

    // MARK: - Layers

    private static func addSine(_ out: inout [Double], at t: Double, freq: Double, decay: Double, level: Double, phase: Double) {
        let start = Int(t * sampleRate)
        guard start < out.count, freq < sampleRate / 2 else { return }
        let w = 2 * Double.pi * freq / sampleRate
        let attack = 0.0003 * sampleRate
        for i in start..<out.count {
            let n = Double(i - start)
            let env = exp(-n / (decay * sampleRate)) * (1 - exp(-n / attack))
            if env < 1e-5 && n > attack { break }
            out[i] += level * env * sin(w * n + phase * 2 * .pi)
        }
    }

    /// A struck resonance: a unit impulse through a high-Q band-pass whose ring time equals
    /// `decay` (Q = pi * f * tau), normalized so the ring starts at amplitude `level`. An impulse
    /// (not a noise burst) keeps every variant's tonal balance consistent, like real impacts.
    private static func addResonator(_ out: inout [Double], at t: Double, freq: Double, decay: Double,
                                     level: Double, rng: inout SplitMix64) {
        let f = min(freq, sampleRate * 0.45)
        let q = max(1, Double.pi * f * decay)
        var bp = Biquad.bandpass(freq: f, q: q)
        let start = Int(t * sampleRate)
        guard start < out.count else { return }
        // RBJ band-pass impulse response starts at ~sin(w0)/(2Q); undo that.
        let w0 = 2 * Double.pi * f / sampleRate
        let g = level * (1 + sin(w0) / (2 * q)) * q / sin(w0)
        var quiet = 0
        for i in start..<out.count {
            let y = bp.process(i == start ? 1 : 0)
            out[i] += g * y
            quiet = abs(y) < 1e-7 ? quiet + 1 : 0
            if quiet > 64 { break }
        }
    }

    private static func addImpulse(_ out: inout [Double], at t: Double, freq: Double, q: Double, level: Double) {
        let start = Int(t * sampleRate)
        guard start < out.count else { return }
        var bp = Biquad.bandpass(freq: freq, q: q)
        let end = min(out.count, start + Int(0.01 * sampleRate))
        for i in start..<end { out[i] += level * bp.process(i == start ? 1 : 0) }
    }

    private static func addNoise(_ out: inout [Double], at t: Double, decay: Double, level: Double,
                                 filter: inout Biquad, rng: inout SplitMix64) {
        let start = Int(t * sampleRate)
        guard start < out.count else { return }
        let tail = Int(0.004 * sampleRate) // let the filter ring out
        for i in start..<out.count {
            let n = Double(i - start)
            let env = exp(-n / (decay * sampleRate))
            if env < 1e-5 && Int(n) > tail { break }
            let x = Double.random(in: -1...1, using: &rng) * env
            out[i] += level * filter.process(x)
        }
    }

    private static func addBump(_ out: inout [Double], at t: Double, pitch: Double, cutoff: Double,
                                level: Double, rng: inout SplitMix64) {
        var lp = Biquad.lowpass(freq: cutoff, q: 0.707)
        addNoise(&out, at: t, decay: 0.004, level: level * 1.5, filter: &lp, rng: &rng)
        addSine(&out, at: t, freq: pitch * 1.6, decay: 0.006, level: level * 0.3, phase: 0)
    }

    private static func addClick(_ out: inout [Double], at t: Double, freq: Double, level: Double, rng: inout SplitMix64) {
        var bp = Biquad.bandpass(freq: freq, q: 6)
        addNoise(&out, at: t, decay: 0.003, level: level * 22, filter: &bp, rng: &rng)
        addSine(&out, at: t, freq: freq * 0.8, decay: 0.003, level: level * 0.6, phase: 0)
        var bp2 = Biquad.bandpass(freq: freq * 1.3, q: 5)
        addNoise(&out, at: t + 0.0025, decay: 0.002, level: level * 12, filter: &bp2, rng: &rng)
    }

    // MARK: - Helpers

    private static func applyFades(_ out: inout [Double]) {
        let fadeIn = min(out.count, Int(0.0003 * sampleRate))
        for i in 0..<fadeIn { out[i] *= Double(i) / Double(fadeIn) }
        let fadeOut = min(out.count, Int(0.008 * sampleRate))
        for k in 0..<fadeOut {
            let i = out.count - fadeOut + k
            out[i] *= 1 - Double(k) / Double(fadeOut)
        }
    }

    private static func normalize(_ x: [Double], peak target: Double) -> [Float] {
        let peak = x.reduce(0) { max($0, abs($1)) }
        let g = peak > 0 ? target / peak : 0
        return x.map { Float($0 * g) }
    }

    private static func jitter(_ amount: Double, _ rng: inout SplitMix64) -> Double {
        1 + Double.random(in: -amount...amount, using: &rng)
    }

    private static func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }
}

/// Deterministic RNG so the same seed always yields the same sound.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// RBJ biquad filter.
struct Biquad {
    private var b0, b1, b2, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    private init(b0: Double, b1: Double, b2: Double, a0: Double, a1: Double, a2: Double) {
        self.b0 = b0 / a0; self.b1 = b1 / a0; self.b2 = b2 / a0
        self.a1 = a1 / a0; self.a2 = a2 / a0
    }

    static func bandpass(freq: Double, q: Double) -> Biquad {
        let w0 = 2 * Double.pi * min(freq, Synth.sampleRate * 0.45) / Synth.sampleRate
        let alpha = sin(w0) / (2 * q)
        return Biquad(b0: alpha, b1: 0, b2: -alpha, a0: 1 + alpha, a1: -2 * cos(w0), a2: 1 - alpha)
    }

    static func lowpass(freq: Double, q: Double) -> Biquad {
        let w0 = 2 * Double.pi * min(freq, Synth.sampleRate * 0.45) / Synth.sampleRate
        let alpha = sin(w0) / (2 * q)
        let c = cos(w0)
        return Biquad(b0: (1 - c) / 2, b1: 1 - c, b2: (1 - c) / 2, a0: 1 + alpha, a1: -2 * c, a2: 1 - alpha)
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }
}
