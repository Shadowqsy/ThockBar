import AppKit
import Observation
import ServiceManagement

@MainActor
@Observable
final class AppState {
    @ObservationIgnored private let sound = SoundEngine()
    @ObservationIgnored private let monitor = KeyMonitor()
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var permissionTimer: Timer?

    var enabled: Bool {
        didSet { defaults.set(enabled, forKey: "enabled"); apply() }
    }

    private(set) var packs: [PackEntry] = []
    private(set) var selectedID: String
    /// Shown in the popover when a pack fails to load or import.
    var errorMessage: String?

    var volume: Double {
        didSet { defaults.set(volume, forKey: "volume"); sound.volume = Float(volume) }
    }

    private(set) var hasPermission = false
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    var selectedPack: PackEntry? { packs.first { $0.id == selectedID } }

    init() {
        defaults.register(defaults: [
            "enabled": true,
            "selectedPack": PackLibrary.defaultID,
            "volume": 0.8,
        ])
        enabled = defaults.bool(forKey: "enabled")
        volume = defaults.double(forKey: "volume")
        let available = PackLibrary.all()
        let saved = defaults.string(forKey: "selectedPack") ?? PackLibrary.defaultID
        selectedID = available.contains { $0.id == saved } ? saved : PackLibrary.defaultID
        packs = available

        sound.volume = Float(volume)
        let sound = self.sound
        monitor.onKey = { keycode, down in sound.play(keycode: keycode, down: down) }
        loadSelected(preview: CommandLine.arguments.contains("--selftest"))
        apply()
    }

    func select(_ id: String) {
        guard id != selectedID else { sound.preview(); return }
        selectedID = id
        defaults.set(id, forKey: "selectedPack")
        loadSelected(preview: true)
    }

    /// Opens a file picker for a Mechvibes pack folder or ZIP and imports it.
    func importPack() {
        let panel = NSOpenPanel()
        panel.title = "Import a Mechvibes sound pack"
        panel.message = "Choose a sound pack folder or ZIP (it contains a config.json)."
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.zip, .folder]
        panel.allowsMultipleSelection = false
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let entry = try PackLibrary.importPack(from: url)
            packs = PackLibrary.all()
            errorMessage = nil
            select(entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ entry: PackEntry) {
        do {
            try PackLibrary.remove(entry)
        } catch {
            errorMessage = error.localizedDescription
        }
        packs = PackLibrary.all()
        if entry.id == selectedID { select(PackLibrary.defaultID) }
    }

    private func loadSelected(preview: Bool) {
        guard let pack = selectedPack ?? packs.first else {
            errorMessage = "No sound packs found."
            return
        }
        sound.load(folder: pack.folder) { [weak self] result in
            MainActor.assumeIsolated {
                switch result {
                case .success:
                    self?.errorMessage = nil
                    if preview { self?.sound.preview() }
                case .failure(let error):
                    self?.errorMessage = "Couldn't load \(pack.name): \(error.localizedDescription)"
                }
            }
        }
    }

    /// Shows the system prompt and opens the Input Monitoring pane.
    func requestPermission() {
        KeyMonitor.requestPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Some macOS versions only honor a fresh Input Monitoring grant after relaunch.
    func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("ThockBar: launch-at-login change failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func apply() {
        if enabled {
            tryStartMonitor()
        } else {
            stopPermissionPolling()
            monitor.stop()
            sound.stop()
        }
    }

    private func tryStartMonitor() {
        if monitor.start() {
            hasPermission = true
            stopPermissionPolling()
        } else {
            hasPermission = false
            guard permissionTimer == nil else { return }
            // Poll until the user grants access, then start without needing a relaunch.
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tryStartMonitor() }
            }
        }
    }

    private func stopPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }
}
