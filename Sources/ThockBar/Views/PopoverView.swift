import SwiftUI
import ThockCore

struct PopoverView: View {
    @Bindable var state: AppState

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if state.enabled && !state.hasPermission {
                permissionCard
            }

            ScrollView {
                GlassEffectContainer(spacing: 8) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(SwitchCategory.allCases, id: \.self) { category in
                            section(category)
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
                Text(state.enabled ? state.selectedRecipe.name : "Paused")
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

    private func section(_ category: SwitchCategory) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(category.title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Switches.all.filter { $0.category == category }) { recipe in
                    SwitchCard(recipe: recipe, selected: recipe.id == state.selectedID) {
                        state.select(recipe.id)
                    }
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
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
    }
}
