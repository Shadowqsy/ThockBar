import AppKit
import Observation
import ServiceManagement
import ThockCore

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

    var selectedID: String {
        didSet {
            defaults.set(selectedID, forKey: "selectedSwitch")
            sound.load(selectedRecipe)
        }
    }

    var volume: Double {
        didSet { defaults.set(volume, forKey: "volume"); sound.volume = Float(volume) }
    }

    private(set) var hasPermission = false
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    var selectedRecipe: SwitchRecipe {
        Switches.recipe(id: selectedID) ?? Switches.all[0]
    }

    init() {
        defaults.register(defaults: [
            "enabled": true,
            "selectedSwitch": Switches.defaultID,
            "volume": 0.8,
        ])
        enabled = defaults.bool(forKey: "enabled")
        let saved = defaults.string(forKey: "selectedSwitch") ?? Switches.defaultID
        selectedID = Switches.recipe(id: saved) != nil ? saved : Switches.defaultID
        volume = defaults.double(forKey: "volume")

        sound.volume = Float(volume)
        sound.load(selectedRecipe)
        let sound = self.sound
        monitor.onKey = { kind, down in sound.play(kind, release: !down) }
        apply()
        if CommandLine.arguments.contains("--selftest") { sound.preview() }
    }

    func select(_ id: String) {
        if id != selectedID { selectedID = id }
        sound.preview()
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
