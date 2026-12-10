import Foundation

public enum SwitchCategory: String, CaseIterable, Sendable {
    case creamy, marbly, tactile, clicky

    public var title: String {
        switch self {
        case .creamy: "Creamy & Thocky"
        case .marbly: "Marbly & Poppy"
        case .tactile: "Tactile"
        case .clicky: "Clicky"
        }
    }

    public var subtitle: String {
        switch self {
        case .creamy: "Creamy linear"
        case .marbly: "Marbly linear"
        case .tactile: "Tactile"
        case .clicky: "Clicky"
        }
    }
}

/// A switch sound profile. Names describe the real switch each recipe is *inspired by*;
/// sounds are synthesized approximations, not recordings.
public struct SwitchRecipe: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: SwitchCategory
    /// Stem color as 0xRRGGBB, used for the dot in the UI.
    public let stemColor: UInt32
    public let params: SynthParams
}

public enum Switches {
    public static let defaultID = "gateron-oil-king"

    public static func recipe(id: String) -> SwitchRecipe? {
        all.first { $0.id == id }
    }

    public static let all: [SwitchRecipe] = [
        // MARK: Creamy & Thocky linears — low body, dark tick, muffled housing.
        .init(id: "gateron-oil-king", name: "Gateron Oil King", category: .creamy, stemColor: 0x1C1C1E,
              params: .init(pitch: 150, decay: 0.030, tickFreq: 1800, tickLevel: 0.25, noiseCutoff: 900, noiseLevel: 0.35)),
        .init(id: "gateron-ink-black-v2", name: "Gateron Ink Black V2", category: .creamy, stemColor: 0x3A3A48,
              params: .init(pitch: 170, decay: 0.026, tickFreq: 2300, tickLevel: 0.35, noiseCutoff: 1200, noiseLevel: 0.35)),
        .init(id: "gateron-milky-yellow-pro", name: "Gateron Milky Yellow Pro", category: .creamy, stemColor: 0xF2C94C,
              params: .init(pitch: 185, decay: 0.028, tickFreq: 2100, tickLevel: 0.30, noiseCutoff: 1000, noiseLevel: 0.45)),
        .init(id: "cherry-mx-black-lubed", name: "Cherry MX Black (lubed)", category: .creamy, stemColor: 0x111111,
              params: .init(pitch: 160, decay: 0.032, tickFreq: 1700, tickLevel: 0.28, noiseCutoff: 850, noiseLevel: 0.35,
                            pingLevel: 0.02, pingFreq: 5200)),
        .init(id: "novelkeys-cream", name: "Novelkeys Cream", category: .creamy, stemColor: 0xF3E5C0,
              params: .init(pitch: 200, decay: 0.024, tickFreq: 2600, tickLevel: 0.40, noiseCutoff: 1500, noiseLevel: 0.40)),
        .init(id: "durock-alpaca", name: "Durock Alpaca", category: .creamy, stemColor: 0xF4B6C2,
              params: .init(pitch: 165, decay: 0.029, tickFreq: 2000, tickLevel: 0.30, noiseCutoff: 950, noiseLevel: 0.32)),

        // MARK: Marbly & Poppy linears — higher body, bright tick.
        .init(id: "gateron-yellow", name: "Gateron Yellow", category: .marbly, stemColor: 0xF5D547,
              params: .init(pitch: 260, decay: 0.020, tickFreq: 3200, tickLevel: 0.50, noiseCutoff: 2000, noiseLevel: 0.40)),
        .init(id: "cherry-mx-red", name: "Cherry MX Red", category: .marbly, stemColor: 0xE0383E,
              params: .init(pitch: 280, decay: 0.018, tickFreq: 3600, tickLevel: 0.50, noiseCutoff: 2400, noiseLevel: 0.45,
                            pingLevel: 0.08, pingFreq: 4800)),
        .init(id: "akko-lavender-purple", name: "Akko Lavender Purple", category: .marbly, stemColor: 0xB497E7,
              params: .init(pitch: 300, decay: 0.019, tickFreq: 3800, tickLevel: 0.55, noiseCutoff: 2600, noiseLevel: 0.40)),
        .init(id: "kailh-box-red", name: "Kailh Box Red", category: .marbly, stemColor: 0xD7263D,
              params: .init(pitch: 270, decay: 0.021, tickFreq: 3400, tickLevel: 0.50, noiseCutoff: 2200, noiseLevel: 0.42)),

        // MARK: Tactiles — bump before bottom-out.
        .init(id: "holy-panda", name: "Holy Panda style", category: .tactile, stemColor: 0xE8D3B0,
              params: .init(pitch: 175, decay: 0.028, tickFreq: 2400, tickLevel: 0.40, noiseCutoff: 1300, noiseLevel: 0.40,
                            bumpLevel: 0.50, bumpLead: 0.012)),
        .init(id: "boba-u4t", name: "Boba U4T", category: .tactile, stemColor: 0xC7B8E8,
              params: .init(pitch: 160, decay: 0.032, tickFreq: 2000, tickLevel: 0.35, noiseCutoff: 1000, noiseLevel: 0.40,
                            bumpLevel: 0.60, bumpLead: 0.014)),
        .init(id: "gateron-brown", name: "Gateron Brown", category: .tactile, stemColor: 0x8B5A2B,
              params: .init(pitch: 240, decay: 0.021, tickFreq: 3000, tickLevel: 0.45, noiseCutoff: 2000, noiseLevel: 0.40,
                            bumpLevel: 0.20, bumpLead: 0.008)),
        .init(id: "cherry-mx-brown", name: "Cherry MX Brown", category: .tactile, stemColor: 0x7A4A24,
              params: .init(pitch: 260, decay: 0.019, tickFreq: 3300, tickLevel: 0.45, noiseCutoff: 2200, noiseLevel: 0.45,
                            bumpLevel: 0.18, bumpLead: 0.008, pingLevel: 0.07, pingFreq: 4900)),
        .init(id: "zealios-v2", name: "Zealios V2", category: .tactile, stemColor: 0x7E57C2,
              params: .init(pitch: 190, decay: 0.025, tickFreq: 2600, tickLevel: 0.40, noiseCutoff: 1500, noiseLevel: 0.38,
                            bumpLevel: 0.45, bumpLead: 0.011)),

        // MARK: Clicky — click jacket / click bar.
        .init(id: "kailh-box-jade", name: "Kailh Box Jade", category: .clicky, stemColor: 0x2BB59A,
              params: .init(pitch: 230, decay: 0.022, tickFreq: 3200, tickLevel: 0.45, noiseCutoff: 2000, noiseLevel: 0.40,
                            clickLevel: 1.0, clickFreq: 4200)),
        .init(id: "kailh-box-white", name: "Kailh Box White", category: .clicky, stemColor: 0xF0F0F0,
              params: .init(pitch: 250, decay: 0.020, tickFreq: 3400, tickLevel: 0.45, noiseCutoff: 2200, noiseLevel: 0.40,
                            clickLevel: 0.8, clickFreq: 5000)),
        .init(id: "cherry-mx-blue", name: "Cherry MX Blue", category: .clicky, stemColor: 0x2F80ED,
              params: .init(pitch: 270, decay: 0.019, tickFreq: 3500, tickLevel: 0.45, noiseCutoff: 2300, noiseLevel: 0.45,
                            clickLevel: 0.7, clickFreq: 3800, pingLevel: 0.06, pingFreq: 4700)),
    ]
}
