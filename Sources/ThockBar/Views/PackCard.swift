import SwiftUI

struct PackCard: View {
    let pack: PackEntry
    let selected: Bool
    let action: () -> Void
    var onRemove: (() -> Void)?

    var body: some View {
        let stem = Color(hex: pack.stemColor)
        Button(action: action) {
            HStack(spacing: 8) {
                Circle()
                    .fill(stem)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5))
                VStack(alignment: .leading, spacing: 1) {
                    Text(pack.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(pack.subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(
            selected ? .regular.tint(stem.opacity(0.35)).interactive() : .regular.interactive(),
            in: .rect(cornerRadius: 10)
        )
        .help(pack.isBundled ? "Recorded \(pack.name), \(pack.subtitle). Click to select and preview."
                             : "\(pack.name). Click to select and preview; right-click to remove.")
        .contextMenu {
            if let onRemove {
                Button("Remove Pack", role: .destructive, action: onRemove)
            }
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
