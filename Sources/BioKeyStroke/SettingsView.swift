import SwiftUI

struct SettingsView: View {
    @ObservedObject var profiles: Profiles
    @State private var draft = TypingPreferences()
    @State private var unlocked = false
    @State private var name = ""
    @State private var password = ""
    @State private var selected: UUID?
    @State private var reveal: String?
    @State private var confirmingDelete = false
    var body: some View {
        Group {
            if unlocked {
                Form {
                    Picker("Profile", selection: $selected) {
                        Text("New profile").tag(UUID?.none)
                        ForEach(profiles.entries) { profile in
                            Text(profile.name).tag(Optional(profile.id))
                        }
                    }
                    TextField("Name", text: $name)
                    SecureField("New password", text: $password)
                    if let id = selected {
                        Button("Rename") { Task { await profiles.rename(id, name: name) } }
                        Button("Replace password") {
                            let value = password
                            password = ""
                            Task { await profiles.replace(id, password: value) }
                        }.disabled(password.isEmpty)
                        Button(reveal == nil ? "Reveal password" : "Hide password") {
                            if reveal != nil { reveal = nil; return }
                            Task {
                                do {
                                    let data = try await Vault.read(id)
                                    guard unlocked, selected == id else { return }
                                    reveal = String(data: data, encoding: .utf8)
                                } catch { profiles.errorMessage = "Password access failed." }
                            }
                        }
                        if let reveal { Text(reveal).privacySensitive().textSelection(.disabled) }
                        Button("Delete profile", role: .destructive) { confirmingDelete = true }
                            .confirmationDialog("Delete this password?", isPresented: $confirmingDelete) {
                                Button("Delete", role: .destructive) {
                                    Task { await profiles.remove(id); selected = nil }
                                }
                            }
                    } else {
                        Button("Add profile") {
                            let value = password
                            password = ""
                            Task { await profiles.add(name: name, password: value) }
                        }.disabled(name.isEmpty || password.isEmpty)
                    }
                    Section("Typing settings") {
                        Picker("Keyboard backend", selection: $draft.backend) {
                            ForEach(TypingBackend.allCases) { backend in
                                Text(backend.title).tag(backend)
                            }
                        }
                        Stepper("Keystroke interval: \(draft.intervalMilliseconds) ms", value: $draft.intervalMilliseconds, in: 5...250, step: 5)
                        Picker("Global shortcut", selection: $draft.functionKey) {
                            ForEach(1...12, id: \.self) { key in Text("F\(key)").tag(key) }
                        }
                        Button("Apply settings") {
                            Task {
                                await profiles.updatePreferences(draft)
                                draft = profiles.preferences
                            }
                        }.disabled(draft == profiles.preferences)
                    }
                    Button("Lock settings") { lock() }
                }.disabled(profiles.busy)
            } else {
                Button("Unlock with Touch ID") {
                    Task {
                        do {
                            let context = try await Vault.authenticate("Open BioKeyStroke settings")
                            context.invalidate()
                            draft = profiles.preferences
                            unlocked = true
                        } catch { profiles.errorMessage = "Authentication failed or cancelled." }
                    }
                }
            }
        }
        .padding(24)
        .frame(minWidth: 420, minHeight: 300)
        .onChange(of: selected) { _, id in
            reveal = nil
            password = ""
            name = profiles.entries.first { $0.id == id }?.name ?? ""
        }
        .onDisappear { lock() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            reveal = nil
        }
        .alert("BioKeyStroke", isPresented: Binding(get: { profiles.errorMessage != nil }, set: { if !$0 { profiles.errorMessage = nil } })) {
            Button("OK") { profiles.errorMessage = nil }
        } message: { Text(profiles.errorMessage ?? "") }
    }
    private func lock() {
        unlocked = false
        reveal = nil
        password = ""
        name = ""
        selected = nil
    }
}
