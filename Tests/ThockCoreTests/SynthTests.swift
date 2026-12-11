import Foundation
import Testing
@testable import ThockCore

@Test func allRecipesRenderCleanly() {
    for r in Switches.all {
        for kind in KeyKind.allCases {
            for release in [false, true] {
                let s = Synth.render(r, kind: kind, release: release, seed: 1)
                #expect(!s.isEmpty, "\(r.id) empty")
                #expect(s.allSatisfy { $0.isFinite }, "\(r.id) non-finite")
                let peak = s.map { abs($0) }.max() ?? 0
                #expect(peak > 0.1 && peak <= 1.0, "\(r.id) peak \(peak)")
            }
        }
    }
}

@Test func lineupIsComplete() {
    #expect(Switches.all.count == 20)
    #expect(Set(Switches.all.map(\.id)).count == 20)
    for cat in SwitchCategory.allCases {
        #expect(Switches.all.contains { $0.category == cat })
    }
}

@Test func defaultIsOilKing() {
    #expect(Switches.defaultID == "gateron-oil-king")
    #expect(Switches.all.first?.id == Switches.defaultID)
    #expect(Switches.recipe(id: Switches.defaultID) != nil)
}

@Test func releaseIsShorterThanPress() {
    let r = Switches.all[0]
    #expect(Synth.render(r, kind: .normal, release: true, seed: 1).count
            < Synth.render(r, kind: .normal, release: false, seed: 1).count)
}

@Test func deterministicPerSeedAndVariesAcrossSeeds() {
    let r = Switches.all[0]
    let a = Synth.render(r, kind: .normal, release: false, seed: 3)
    let b = Synth.render(r, kind: .normal, release: false, seed: 3)
    let c = Synth.render(r, kind: .normal, release: false, seed: 4)
    #expect(a == b)
    #expect(a != c)
}

/// Fraction of energy below ~400 Hz (one-pole low-pass).
private func lowEnergyRatio(_ s: [Float]) -> Double {
    let a = exp(-2 * Double.pi * 400 / Synth.sampleRate)
    var y = 0.0, low = 0.0, total = 0.0
    for x in s {
        y = (1 - a) * Double(x) + a * y
        low += y * y
        total += Double(x) * Double(x)
    }
    return low / total
}

/// Variants should vary like real keystrokes do, not change character. Across the 26 letter
/// keys of the real Cherry recordings, the low-energy share ranged ~0.3x-2.6x of its mean
/// (one MX Brown key reached 6.6x), so each variant must stay within 0.35x-2.7x.
@Test func variantsKeepTheirCharacter() {
    for r in Switches.all {
        let ratios = (UInt64(1)...16).map { lowEnergyRatio(Synth.render(r, kind: .normal, release: false, seed: $0)) }
        let mean = ratios.reduce(0, +) / Double(ratios.count)
        for x in ratios {
            #expect(x < mean * 2.7 && x > mean * 0.35, "\(r.id): variant \(x) vs mean \(mean)")
        }
    }
}

@Test func stabilizedKeysSoundDeeper() {
    for r in Switches.all {
        var normal = 0.0, stab = 0.0
        // Average over many variants: each one varies a little, like real keystrokes.
        for seed in UInt64(1)...16 {
            normal += lowEnergyRatio(Synth.render(r, kind: .normal, release: false, seed: seed))
            stab += lowEnergyRatio(Synth.render(r, kind: .stabilized, release: false, seed: seed))
        }
        #expect(stab > normal, "\(r.id): stabilized not deeper")
    }
}

/// Spectral flatness (200 Hz-10 kHz) of the first 2048 samples after onset, by plain DFT.
/// Noise-like thuds score ~0.05-0.3 (real switch recordings measured 0.05-0.29); pitched
/// ringing that sounds like water drops scores ~0.01.
private func flatness(_ s: [Float]) -> Double {
    let peak = s.map { abs($0) }.max() ?? 0
    let on = max(0, (s.firstIndex { abs($0) > peak * 0.1 } ?? 0) - 48)
    let n = 2048
    var x = [Double](repeating: 0, count: n)
    for i in 0..<n where on + i < s.count {
        x[i] = Double(s[on + i]) * (0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n)))
    }
    var logSum = 0.0, sum = 0.0, count = 0.0
    for k in 1..<(n / 2) {
        let hz = Double(k) * Synth.sampleRate / Double(n)
        guard hz >= 200 && hz <= 10_000 else { continue }
        var re = 0.0, im = 0.0
        let w = 2 * Double.pi * Double(k) / Double(n)
        for i in 0..<n { re += x[i] * cos(w * Double(i)); im -= x[i] * sin(w * Double(i)) }
        let p = re * re + im * im + 1e-20
        logSum += log(p); sum += p; count += 1
    }
    return exp(logSum / count) / (sum / count)
}

@Test func switchesThudInsteadOfRingingLikeWaterDrops() {
    for r in Switches.all {
        for release in [false, true] {
            var f = 0.0
            for seed in UInt64(1)...3 { f += flatness(Synth.render(r, kind: .normal, release: release, seed: seed)) / 3 }
            #expect(f > 0.04, "\(r.id) \(release ? "release" : "press") is too tonal: flatness \(f)")
        }
    }
}
