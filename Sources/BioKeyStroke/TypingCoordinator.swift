import AppKit
import ApplicationServices
import SwiftUI

@MainActor
final class TypingCoordinator: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var registered = false
    private var hotKey: HotKey?
    private var task: Task<Void, Never>?

    func start(profiles: Profiles) {
        guard hotKey == nil else { return }
        let key = HotKey { [weak self, weak profiles] in
            guard let self, let profiles else { return }
            self.trigger(profiles: profiles)
        }
        let status = key.register()
        registered = status == 0
        if registered { hotKey = key }
        else { profiles.errorMessage = "F6 could not be registered." }
    }

    func stop() {
        task?.cancel()
        hotKey?.unregister()
        hotKey = nil
        registered = false
    }

    private func trigger(profiles: Profiles) {
        guard !running, !profiles.busy, let id = profiles.activeID else { return }
        do {
            let target = try TypingTarget.capture()
            running = true
            task = Task { [weak self] in
                guard let self else { return }
                defer { self.running = false; self.task = nil }
                do {
                    try await profiles.performTyping(id: id, target: target)
                } catch {
                    profiles.errorMessage = "Typing stopped or authentication failed. Check the target before retrying."
                }
            }
        } catch {
            profiles.errorMessage = "Cannot verify the target. Check Accessibility permission and focus."
        }
    }
}
