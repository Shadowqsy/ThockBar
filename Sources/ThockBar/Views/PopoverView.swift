import SwiftUI

struct PopoverView: View {
    @Bindable var state: AppState

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if state.enabled && !state.hasPermission {
                permissionCard
            }

            if let message = state.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ScrollView {
                GlassEffectContainer(spacing: 8) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(PackLibrary.groupOrder, id: \.self) { group in
                            section(group)
                        }
                    }
                    .padding(2)
                }
            }
            .frame(height: 340)
            .scrollIndicators(.never)

            volumeRow

            Divider()

            footer
        }
        .padding(16)
        .frame(width: 380)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard.fill")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("ThockBar").font(.headline)
                Text(state.enabled ? (state.selectedPack.map { "\($0.name) · \($0.subtitle)" } ?? "") : "Paused")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: $state.enabled)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("One-time setup", systemImage: "hand.raised.fill")
                .font(.subheadline.weight(.semibold))
            Text("To hear your keys in every app, allow ThockBar under Input Monitoring. It only listens for when a key goes down or up. It never records or sends what you type.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Grant Access") { state.requestPermission() }
                    .buttonStyle(.glassProminent)
                Button("Already granted? Relaunch") { state.relaunch() }
                    .buttonStyle(.glass)
            }
            .controlSize(.small)
        }
        .padding(12)
        .glassEffect(.regular.tint(.orange.opacity(0.2)), in: .rect(cornerRadius: 12))
    }

    private func section(_ group: String) -> some View {
        let packs = state.packs.filter { $0.group == group }
        let isImported = group == PackLibrary.importedGroup
        return VStack(alignment: .leading, spacing: 6) {
            if !packs.isEmpty || isImported {
                HStack {
                    Text(group.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isImported {
                        Button { state.importPack() } label: {
                            Label("Import Pack…", systemImage: "plus")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .buttonStyle(.glass)
                        .controlSize(.mini)
                        .help("Add a Mechvibes-format sound pack (folder or ZIP), e.g. from mechvibes.com")
                    }
                }
                .padding(.horizontal, 2)
            }
            if isImported && packs.isEmpty {
                Text("Import Mechvibes packs (folder or ZIP) to add more switches, like creamy or thocky ones from mechvibes.com.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(packs) { pack in
                    PackCard(pack: pack, selected: pack.id == state.selectedID,
                             action: { state.select(pack.id) },
                             onRemove: pack.isBundled ? nil : { state.remove(pack) })
                }
            }
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            Slider(value: $state.volume, in: 0...1)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    private var footer: some View {
        HStack {
            Toggle("Launch at login", isOn: Binding(
                get: { state.launchAtLogin },
                set: { state.setLaunchAtLogin($0) }
            ))
            .toggleStyle(.checkbox)
            .font(.caption)
            Spacer()
            Link("Sounds: Mechvibes, CC BY 4.0", destination: URL(string: "https://mechvibes.com")!)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .help("Keyboard sounds from Mechvibes (https://mechvibes.com), licensed CC BY 4.0. Trimmed and re-encoded by ThockBar.")
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
    }
}
