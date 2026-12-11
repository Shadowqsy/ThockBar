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
    // spectral centroid, decay time, and tonality: real switches are noisy thuds, not pitched).
    //  - Cherry MX Black, Red, Brown, Blue: profiles measured from real recordings
    //    (Mechvibes MIT sound packs; used for analysis only, not shipped).
    //  - Every other switch: a target profile shifted from the nearest Cherry recording by that
    //    switch's known character (creamy = darker and fuller, marbly = brighter, ...).
    //  - Buttercream is a ThockBar original: the creamiest profile, fitted to a target darker
    //    and softer than Oil King (deep low-mid thock, very little high end or scratch).
    //  - Abyss is a ThockBar original: the deepest, thockiest profile, fitted to a target well
    //    below Buttercream (dominant low-mid thock, almost no click).
    public static let all: [SwitchRecipe] = [
        // MARK: Creamy & Thocky linears
        .init(id: "gateron-oil-king", name: "Gateron Oil King", category: .creamy, stemColor: 0x1C1C1E,
              params: .init(pitch: 516, decay: 0.0097, tickFreq: 2338, tickLevel: 0.08, noiseCutoff: 5875, noiseLevel: 0.36, bodyQ: 12.0)),
        .init(id: "buttercream", name: "Buttercream", category: .creamy, stemColor: 0xFFF1D6,
              params: .init(pitch: 499, decay: 0.0114, tickFreq: 1560, tickLevel: 0.38, noiseCutoff: 646, noiseLevel: 0.23, bodyQ: 4.0)),
        .init(id: "abyss", name: "Abyss", category: .creamy, stemColor: 0x2B1B3D,
              params: .init(pitch: 306, decay: 0.0109, tickFreq: 2169, tickLevel: 0.25, noiseCutoff: 1982, noiseLevel: 0.15, bodyQ: 3.0)),
        .init(id: "gateron-ink-black-v2", name: "Gateron Ink Black V2", category: .creamy, stemColor: 0x3A3A48,
              params: .init(pitch: 511, decay: 0.0125, tickFreq: 1995, tickLevel: 0.50, noiseCutoff: 1570, noiseLevel: 0.15, bodyQ: 9.71)),
        .init(id: "gateron-milky-yellow-pro", name: "Gateron Milky Yellow Pro", category: .creamy, stemColor: 0xF2C94C,
              params: .init(pitch: 512, decay: 0.0079, tickFreq: 2065, tickLevel: 0.23, noiseCutoff: 5244, noiseLevel: 0.26, bodyQ: 6.54)),
        .init(id: "cherry-mx-black-lubed", name: "Cherry MX Black (lubed)", category: .creamy, stemColor: 0x111111,
              params: .init(pitch: 546, decay: 0.0065, tickFreq: 6803, tickLevel: 0.44, noiseCutoff: 1706, noiseLevel: 0.80,
                            pingLevel: 0.02, pingFreq: 5200, bodyQ: 2.12)),
        .init(id: "novelkeys-cream", name: "Novelkeys Cream", category: .creamy, stemColor: 0xF3E5C0,
              params: .init(pitch: 603, decay: 0.0114, tickFreq: 1678, tickLevel: 0.66, noiseCutoff: 2132, noiseLevel: 0.72, bodyQ: 11.26)),
        .init(id: "durock-alpaca", name: "Durock Alpaca", category: .creamy, stemColor: 0xF4B6C2,
              params: .init(pitch: 529, decay: 0.0091, tickFreq: 4311, tickLevel: 0.10, noiseCutoff: 2472, noiseLevel: 0.73, bodyQ: 8.26)),

        // MARK: Marbly & Poppy linears
        .init(id: "gateron-yellow", name: "Gateron Yellow", category: .marbly, stemColor: 0xF5D547,
              params: .init(pitch: 813, decay: 0.0063, tickFreq: 4129, tickLevel: 0.20, noiseCutoff: 7123, noiseLevel: 0.24, bodyQ: 6.81)),
        .init(id: "cherry-mx-red", name: "Cherry MX Red", category: .marbly, stemColor: 0xE0383E,
              params: .init(pitch: 543, decay: 0.0157, tickFreq: 763, tickLevel: 1.34, noiseCutoff: 766, noiseLevel: 0.37,
                            pingLevel: 0.05, pingFreq: 4800, bodyQ: 9.27)),
        .init(id: "akko-lavender-purple", name: "Akko Lavender Purple", category: .marbly, stemColor: 0xB497E7,
              params: .init(pitch: 720, decay: 0.0109, tickFreq: 4401, tickLevel: 1.05, noiseCutoff: 12059, noiseLevel: 0.83, bodyQ: 12.0)),
        .init(id: "kailh-box-red", name: "Kailh Box Red", category: .marbly, stemColor: 0xD7263D,
              params: .init(pitch: 1115, decay: 0.0041, tickFreq: 6876, tickLevel: 0.05, noiseCutoff: 10006, noiseLevel: 0.57, bodyQ: 11.74)),

        // MARK: Tactile
        .init(id: "holy-panda", name: "Holy Panda style", category: .tactile, stemColor: 0xE8D3B0,
              params: .init(pitch: 513, decay: 0.0080, tickFreq: 1668, tickLevel: 0.13, noiseCutoff: 1143, noiseLevel: 0.12,
                            bumpLevel: 0.70, bumpLead: 0.012, bodyQ: 2.18)),
        .init(id: "boba-u4t", name: "Boba U4T", category: .tactile, stemColor: 0xC7B8E8,
              params: .init(pitch: 483, decay: 0.0125, tickFreq: 4704, tickLevel: 0.31, noiseCutoff: 8734, noiseLevel: 0.08,
                            bumpLevel: 0.80, bumpLead: 0.014, bodyQ: 3.36)),
        .init(id: "gateron-brown", name: "Gateron Brown", category: .tactile, stemColor: 0x8B5A2B,
              params: .init(pitch: 472, decay: 0.0074, tickFreq: 5408, tickLevel: 0.15, noiseCutoff: 6234, noiseLevel: 0.53,
                            bumpLevel: 0.25, bumpLead: 0.008, bodyQ: 1.46)),
        .init(id: "cherry-mx-brown", name: "Cherry MX Brown", category: .tactile, stemColor: 0x7A4A24,
              params: .init(pitch: 427, decay: 0.0127, tickFreq: 1199, tickLevel: 0.81, noiseCutoff: 7902, noiseLevel: 0.13,
                            bumpLevel: 0.35, bumpLead: 0.008, pingLevel: 0.05, pingFreq: 4900, bodyQ: 3.11)),
        .init(id: "zealios-v2", name: "Zealios V2", category: .tactile, stemColor: 0x7E57C2,
              params: .init(pitch: 481, decay: 0.0074, tickFreq: 3105, tickLevel: 0.03, noiseCutoff: 4774, noiseLevel: 0.08,
                            bumpLevel: 0.60, bumpLead: 0.011, bodyQ: 2.20)),

        // MARK: Clicky
        .init(id: "kailh-box-jade", name: "Kailh Box Jade", category: .clicky, stemColor: 0x2BB59A,
              params: .init(pitch: 1813, decay: 0.0301, tickFreq: 3305, tickLevel: 0.47, noiseCutoff: 5313, noiseLevel: 1.05,
                            clickLevel: 1.64, clickFreq: 6745, bodyQ: 0.85)),
        .init(id: "kailh-box-white", name: "Kailh Box White", category: .clicky, stemColor: 0xF0F0F0,
              params: .init(pitch: 3239, decay: 0.0135, tickFreq: 8345, tickLevel: 1.22, noiseCutoff: 11837, noiseLevel: 2.21,
                            clickLevel: 1.70, clickFreq: 6903, bodyQ: 3.68)),
        .init(id: "cherry-mx-blue", name: "Cherry MX Blue", category: .clicky, stemColor: 0x2F80ED,
              params: .init(pitch: 1922, decay: 0.0258, tickFreq: 1662, tickLevel: 0.36, noiseCutoff: 2111, noiseLevel: 0.08,
                            clickLevel: 0.74, clickFreq: 4818, pingLevel: 0.05, pingFreq: 4700, bodyQ: 1.94)),
    ]
}
