import SwiftUI
import AppKit
import ApplicationServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let profiles = Profiles()
    let coordinator = TypingCoordinator()
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        coordinator.start(profiles: profiles)
    }
    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stop()
    }
}

@main
struct BioKeyStrokeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        MenuBarExtra {
            MenuContent(profiles: delegate.profiles, coordinator: delegate.coordinator)
        } label: {
            MenuLabel(profiles: delegate.profiles)
        }
        Settings { SettingsView(profiles: delegate.profiles) }
    }
}

private struct MenuLabel: View {
    @ObservedObject var profiles: Profiles
    var body: some View {
        Label(profiles.active?.name ?? "BioKeyStroke", systemImage: "key.fill")
    }
}

private struct MenuContent: View {
    @ObservedObject var profiles: Profiles
    @ObservedObject var coordinator: TypingCoordinator
    var body: some View {
        ForEach(profiles.entries) { profile in
            Button {
                Task { await profiles.select(profile.id) }
            } label: {
                if profiles.activeID == profile.id {
                    Label(profile.name, systemImage: "checkmark")
                } else { Text(profile.name) }
            }.disabled(profiles.busy || coordinator.running)
        }
        Divider()
        Text(coordinator.running ? "Typing operation in progress" : coordinator.registered ? "Type active password: F\(profiles.preferences.functionKey)" : "Shortcut unavailable")
        if !AXIsProcessTrusted() {
            Button("Request Accessibility permission") {
                let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
        }
        SettingsLink { Text("Settings…") }
        if let error = profiles.errorMessage {
            Text(error)
            Button("Dismiss error") { profiles.errorMessage = nil }
        }
        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }
}
