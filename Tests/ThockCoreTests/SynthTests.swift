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
    #expect(Switches.all.count == 18)
    #expect(Set(Switches.all.map(\.id)).count == 18)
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

@Test func stabilizedKeysSoundDeeper() {
    for r in Switches.all {
        var normal = 0.0, stab = 0.0
        for seed in UInt64(1)...4 {
            normal += lowEnergyRatio(Synth.render(r, kind: .normal, release: false, seed: seed))
            stab += lowEnergyRatio(Synth.render(r, kind: .stabilized, release: false, seed: seed))
        }
        #expect(stab > normal, "\(r.id): stabilized not deeper")
    }
}
