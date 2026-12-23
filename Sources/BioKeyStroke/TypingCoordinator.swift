import AppKit
import Carbon
import Combine
import ApplicationServices
import SwiftUI

@MainActor
final class TypingCoordinator: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var registered = false
    private var observation: AnyCancellable?
    private var hotKey: HotKey?
    private var externalObserver: NSObjectProtocol?
    private var task: Task<Void, Never>?

    func start(profiles: Profiles) {
        guard observation == nil else { return }
        externalObserver = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.duszekjk.biokeystroke.requestTyping"), object: nil, queue: .main) { [weak self, weak profiles] _ in
            Task { @MainActor in
                guard let self, let profiles else { return }
                self.trigger(profiles: profiles)
            }
        }
        observation = profiles.$preferences.map(\.functionKey).removeDuplicates().sink { [weak self, weak profiles] number in
            guard let self, let profiles else { return }
            self.register(number: number, profiles: profiles)
        }
    }

    private func register(number: Int, profiles: Profiles) {
        hotKey?.unregister()
        hotKey = nil
        let codes = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12]
        guard (1...12).contains(number) else { registered = false; return }
        let key = HotKey { [weak self, weak profiles] in
            guard let self, let profiles else { return }
            self.trigger(profiles: profiles)
        }
        let status = key.register(keyCode: UInt32(codes[number - 1]))
        registered = status == 0
        if registered { hotKey = key }
        else { profiles.errorMessage = "The selected shortcut could not be registered." }
    }

    func stop() {
        if let externalObserver { DistributedNotificationCenter.default().removeObserver(externalObserver) }
        externalObserver = nil
        observation?.cancel()
        observation = nil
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
                    profiles.errorMessage = "Typing stopped: \(error.localizedDescription)"
                }
            }
        } catch {
            profiles.errorMessage = error.localizedDescription
        }
    }
}
