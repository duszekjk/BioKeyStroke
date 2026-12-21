import SwiftUI
import AppKit

@main
struct BioKeyStrokeApp: App {
    @StateObject private var profiles = Profiles()
    var body: some Scene {
        MenuBarExtra(profiles.active?.name ?? "BioKeyStroke", systemImage: "key.fill") {
            ForEach(profiles.entries) { profile in
                Button {
                    Task { await profiles.select(profile.id) }
                } label: {
                    if profiles.activeID == profile.id {
                        Label(profile.name, systemImage: "checkmark")
                    } else { Text(profile.name) }
                }.disabled(profiles.busy)
            }
            Divider()
            Text("Password typing not yet enabled")
            SettingsLink { Text("Settings…") }
            if let error = profiles.errorMessage {
                Text(error)
                Button("Dismiss error") { profiles.errorMessage = nil }
            }
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        Settings { SettingsView(profiles: profiles) }
    }
}
