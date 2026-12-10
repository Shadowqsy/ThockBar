import SwiftUI

@main
struct ThockBarApp: App {
    @State private var state = AppState()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(state: state)
        } label: {
            Image(systemName: state.enabled ? "keyboard.fill" : "keyboard")
        }
        .menuBarExtraStyle(.window)
    }
}
