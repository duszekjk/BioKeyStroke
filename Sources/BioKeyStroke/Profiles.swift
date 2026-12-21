import Foundation
import SwiftUI

struct PasswordProfile: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
}

@MainActor
final class Profiles: ObservableObject {
    @Published private(set) var entries: [PasswordProfile] = []
    @Published private(set) var activeID: UUID?
    @Published private(set) var preferences = TypingPreferences()
    @Published private(set) var busy = false
    @Published var errorMessage: String?
    private let defaults = UserDefaults.standard
    private let metadataKey = "profiles.v1"
    private struct Metadata: Codable {
        var entries: [PasswordProfile]
        var activeID: UUID?
    }
    init() {
        if let data = defaults.data(forKey: "typingPreferences.v1"),
           let value = try? JSONDecoder().decode(TypingPreferences.self, from: data), value.valid {
            preferences = value
        }
        if let data = defaults.data(forKey: metadataKey),
           let metadata = try? JSONDecoder().decode(Metadata.self, from: data) {
            entries = metadata.entries
            activeID = metadata.entries.contains { $0.id == metadata.activeID } ? metadata.activeID : nil
        }
    }
    var active: PasswordProfile? { entries.first { $0.id == activeID } }
    private func persist() throws {
        let data = try JSONEncoder().encode(Metadata(entries: entries, activeID: activeID))
        defaults.set(data, forKey: metadataKey)
    }
    private func operation(_ work: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        errorMessage = nil
        do { try await work() } catch {
            let failure = error as NSError
            errorMessage = "\(error.localizedDescription) [\(failure.domain): \(failure.code)]"
        }
    }
    func performTyping(id: UUID, target: TypingTarget) async throws {
        guard !busy, activeID == id else { throw VaultError.unavailable }
        busy = true
        defer { busy = false }
        try await PasswordTyping.type(id, into: target, physical: preferences.backend == .physical, intervalMilliseconds: preferences.intervalMilliseconds)
    }
    func updatePreferences(_ value: TypingPreferences) async {
        await operation {
            guard value.valid else { throw VaultError.invalidData }
            let context = try await Vault.authenticate("Change typing settings")
            defer { context.invalidate() }
            let data = try JSONEncoder().encode(value)
            defaults.set(data, forKey: "typingPreferences.v1")
            preferences = value
        }
    }
    func select(_ id: UUID) async {
        await operation {
            guard entries.contains(where: { $0.id == id }) else { return }
            let context = try await Vault.authenticate("Change active password")
            defer { context.invalidate() }
            activeID = id
            try persist()
        }
    }
    func add(name: String, password: String) async {
        await operation {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !password.isEmpty else { throw VaultError.invalidData }
            let id = UUID()
            try await Vault.add(id, secret: Data(password.utf8))
            entries.append(PasswordProfile(id: id, name: name))
            if activeID == nil { activeID = id }
            try persist()
        }
    }
    func rename(_ id: UUID, name: String) async {
        await operation {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, let index = entries.firstIndex(where: { $0.id == id }) else { throw VaultError.invalidData }
            let context = try await Vault.authenticate("Rename password profile")
            defer { context.invalidate() }
            entries[index].name = name
            try persist()
        }
    }
    func replace(_ id: UUID, password: String) async {
        await operation {
            guard entries.contains(where: { $0.id == id }), !password.isEmpty else { throw VaultError.invalidData }
            try await Vault.replace(id, secret: Data(password.utf8))
        }
    }
    func remove(_ id: UUID) async {
        await operation {
            guard entries.contains(where: { $0.id == id }) else { return }
            try await Vault.remove(id)
            entries.removeAll { $0.id == id }
            if activeID == id { activeID = nil }
            try persist()
        }
    }
}
