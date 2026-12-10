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

    // How these were tuned: an offline fitter searched the parameters so each synthesized
    // press/release matches a measured profile (energy split <500 Hz / 0.5-2k / 2-6k / >6k,
    // spectral centroid, decay time).
    //  - Cherry MX Black, Red, Brown, Blue: profiles measured from real recordings
    //    (Mechvibes MIT sound packs; used for analysis only, not shipped).
    //  - Every other switch: a target profile shifted from the nearest Cherry recording by that
    //    switch's known character (creamy = darker and fuller, marbly = brighter, ...).
    //  - Buttercream is a ThockBar original: the creamiest profile, fitted to a target darker
    //    and softer than Oil King (deep low-mid thock, very little high end or scratch).
    //  - Abyss is a ThockBar original: the deepest, thockiest profile (centroid ~600 Hz), hand-tuned
    //    with a 450 Hz body: as deep as stays clearly audible on laptop speakers, long soft ring,
    //    almost no click.
    //  - Kailh Box White reuses the MX Blue fit with a crisper, higher click.
    public static let all: [SwitchRecipe] = [
        // MARK: Creamy & Thocky linears
        .init(id: "gateron-oil-king", name: "Gateron Oil King", category: .creamy, stemColor: 0x1C1C1E,
              params: .init(pitch: 511, decay: 0.0125, tickFreq: 2988, tickLevel: 1.23, noiseCutoff: 3042, noiseLevel: 2.40)),
        .init(id: "buttercream", name: "Buttercream", category: .creamy, stemColor: 0xFFF1D6,
              params: .init(pitch: 504, decay: 0.0132, tickFreq: 2631, tickLevel: 0.74, noiseCutoff: 5273, noiseLevel: 1.15)),
        .init(id: "abyss", name: "Abyss", category: .creamy, stemColor: 0x2B1B3D,
              params: .init(pitch: 450, decay: 0.024, tickFreq: 2000, tickLevel: 1.2, noiseCutoff: 2500, noiseLevel: 0.35)),
        .init(id: "gateron-ink-black-v2", name: "Gateron Ink Black V2", category: .creamy, stemColor: 0x3A3A48,
              params: .init(pitch: 492, decay: 0.0285, tickFreq: 4701, tickLevel: 3.26, noiseCutoff: 4641, noiseLevel: 1.60)),
        .init(id: "gateron-milky-yellow-pro", name: "Gateron Milky Yellow Pro", category: .creamy, stemColor: 0xF2C94C,
              params: .init(pitch: 513, decay: 0.0103, tickFreq: 1633, tickLevel: 0.36, noiseCutoff: 8658, noiseLevel: 1.74)),
        .init(id: "cherry-mx-black-lubed", name: "Cherry MX Black (lubed)", category: .creamy, stemColor: 0x111111,
              params: .init(pitch: 2064, decay: 0.0092, tickFreq: 3642, tickLevel: 2.02, noiseCutoff: 5188, noiseLevel: 0.67,
                            pingLevel: 0.02, pingFreq: 5200)),
        .init(id: "novelkeys-cream", name: "Novelkeys Cream", category: .creamy, stemColor: 0xF3E5C0,
              params: .init(pitch: 1094, decay: 0.0161, tickFreq: 5730, tickLevel: 2.36, noiseCutoff: 3656, noiseLevel: 1.54)),
        .init(id: "durock-alpaca", name: "Durock Alpaca", category: .creamy, stemColor: 0xF4B6C2,
              params: .init(pitch: 1130, decay: 0.0085, tickFreq: 2793, tickLevel: 0.06, noiseCutoff: 6613, noiseLevel: 0.36)),

        // MARK: Marbly & Poppy linears
        .init(id: "gateron-yellow", name: "Gateron Yellow", category: .marbly, stemColor: 0xF5D547,
              params: .init(pitch: 1125, decay: 0.0125, tickFreq: 2261, tickLevel: 2.04, noiseCutoff: 9245, noiseLevel: 1.96)),
        .init(id: "cherry-mx-red", name: "Cherry MX Red", category: .marbly, stemColor: 0xE0383E,
              params: .init(pitch: 533, decay: 0.0074, tickFreq: 3274, tickLevel: 0.58, noiseCutoff: 929, noiseLevel: 0.98,
                            pingLevel: 0.05, pingFreq: 4800)),
        .init(id: "akko-lavender-purple", name: "Akko Lavender Purple", category: .marbly, stemColor: 0xB497E7,
              params: .init(pitch: 1099, decay: 0.0143, tickFreq: 6966, tickLevel: 3.03, noiseCutoff: 6904, noiseLevel: 2.87)),
        .init(id: "kailh-box-red", name: "Kailh Box Red", category: .marbly, stemColor: 0xD7263D,
              params: .init(pitch: 1059, decay: 0.0072, tickFreq: 1085, tickLevel: 0.15, noiseCutoff: 4210, noiseLevel: 4.24)),

        // MARK: Tactile
        .init(id: "holy-panda", name: "Holy Panda style", category: .tactile, stemColor: 0xE8D3B0,
              params: .init(pitch: 1170, decay: 0.0189, tickFreq: 1151, tickLevel: 3.72, noiseCutoff: 4833, noiseLevel: 1.21,
                            bumpLevel: 0.70, bumpLead: 0.012)),
        .init(id: "boba-u4t", name: "Boba U4T", category: .tactile, stemColor: 0xC7B8E8,
              params: .init(pitch: 1164, decay: 0.0189, tickFreq: 2907, tickLevel: 2.09, noiseCutoff: 832, noiseLevel: 1.02,
                            bumpLevel: 0.80, bumpLead: 0.014)),
        .init(id: "gateron-brown", name: "Gateron Brown", category: .tactile, stemColor: 0x8B5A2B,
              params: .init(pitch: 2116, decay: 0.0100, tickFreq: 3597, tickLevel: 0.56, noiseCutoff: 828, noiseLevel: 7.40,
                            bumpLevel: 0.25, bumpLead: 0.008)),
        .init(id: "cherry-mx-brown", name: "Cherry MX Brown", category: .tactile, stemColor: 0x7A4A24,
              params: .init(pitch: 314, decay: 0.0062, tickFreq: 7072, tickLevel: 0.41, noiseCutoff: 2848, noiseLevel: 1.14,
                            bumpLevel: 0.35, bumpLead: 0.008, pingLevel: 0.05, pingFreq: 4900)),
        .init(id: "zealios-v2", name: "Zealios V2", category: .tactile, stemColor: 0x7E57C2,
              params: .init(pitch: 1167, decay: 0.0073, tickFreq: 2415, tickLevel: 0.07, noiseCutoff: 9688, noiseLevel: 0.58,
                            bumpLevel: 0.60, bumpLead: 0.011)),

        // MARK: Clicky
        .init(id: "kailh-box-jade", name: "Kailh Box Jade", category: .clicky, stemColor: 0x2BB59A,
              params: .init(pitch: 1133, decay: 0.0059, tickFreq: 3296, tickLevel: 1.44, noiseCutoff: 3222, noiseLevel: 0.64,
                            clickLevel: 1.69, clickFreq: 7083)),
        .init(id: "kailh-box-white", name: "Kailh Box White", category: .clicky, stemColor: 0xF0F0F0,
              params: .init(pitch: 1163, decay: 0.0065, tickFreq: 4446, tickLevel: 1.28, noiseCutoff: 6710, noiseLevel: 0.77,
                            clickLevel: 2.0, clickFreq: 8500)),
        .init(id: "cherry-mx-blue", name: "Cherry MX Blue", category: .clicky, stemColor: 0x2F80ED,
              params: .init(pitch: 1163, decay: 0.0065, tickFreq: 4446, tickLevel: 1.28, noiseCutoff: 6710, noiseLevel: 0.77,
                            clickLevel: 1.99, clickFreq: 6472, pingLevel: 0.05, pingFreq: 4700)),
    ]
}
