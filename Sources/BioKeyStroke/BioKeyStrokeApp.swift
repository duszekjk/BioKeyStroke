import SwiftUI
import AppKit
import ApplicationServices

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let profiles = Profiles()
    let coordinator = TypingCoordinator()
    private var settingsWindow: NSWindow?
    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(profiles: profiles)))
            window.title = "BioKeyStroke Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 640, height: 680))
            window.minSize = NSSize(width: 520, height: 440)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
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
            MenuContent(profiles: delegate.profiles, coordinator: delegate.coordinator, showSettings: { delegate.showSettings() })
        } label: {
            MenuLabel(profiles: delegate.profiles)
        }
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
    let showSettings: () -> Void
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
        Text(AXIsProcessTrusted() ? "Accessibility: authorized" : "Accessibility: not authorized")
        if !AXIsProcessTrusted() {
            Button("Request Accessibility permission") {
                let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            }
        }
        Button("Settings…", action: showSettings)
        if let error = profiles.errorMessage {
            Text(error)
            Button("Dismiss error") { profiles.errorMessage = nil }
        }
        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }
}
