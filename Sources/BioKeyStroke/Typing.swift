import AppKit
import ApplicationServices
import Foundation

enum TypingError: LocalizedError {
    case permission, target, unsupported, event
    case noForeground, ownApplication, focusQuery(String, Int32), invalidFocus(String), changedFocus

    var errorDescription: String? {
        switch self {
        case .permission: return "Accessibility permission is not effective for this running copy of BioKeyStroke."
        case .target: return "Cannot verify the target."
        case .unsupported: return "Password contains unsupported characters."
        case .event: return "Cannot create keyboard event."
        case .noForeground: return "No foreground application found."
        case .ownApplication: return "BioKeyStroke itself is foreground. Focus the destination first."
        case let .focusQuery(app, code): return "Cannot obtain focused element in \(app). Accessibility error: \(code)."
        case let .invalidFocus(app): return "No valid focused accessibility element in \(app)."
        case .changedFocus: return "The focused target changed. Typing stopped."
        }
    }
}

@MainActor
struct TypingTarget {
    let pid: pid_t
    let element: AXUIElement

    static func capture() throws -> Self {
        guard AXIsProcessTrusted() else { throw TypingError.permission }
        guard let app = NSWorkspace.shared.frontmostApplication else { throw TypingError.noForeground }
        guard app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { throw TypingError.ownApplication }
        let name = app.localizedName ?? app.bundleIdentifier ?? "Unknown application"
        let root = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &value)
        guard status == .success else { throw TypingError.focusQuery(name, status.rawValue) }
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { throw TypingError.invalidFocus(name) }
        return Self(pid: app.processIdentifier, element: value as! AXUIElement)
    }

    func verify() throws {
        let current = try Self.capture()
        guard current.pid == pid, CFEqual(current.element, element) else { throw TypingError.changedFocus }
    }
}

@MainActor
enum PasswordTyping {
    // Physical keycodes are preferred for remote desktop compatibility.
    static func type(_ id: UUID, into target: TypingTarget, physical: Bool = true, intervalMilliseconds: Int = 20) async throws {
        var data = try await Vault.read(id)
        defer { data.resetBytes(in: 0..<data.count) }
        try target.verify()
        guard let password = String(data: data, encoding: .utf8),
              !password.isEmpty,
              !password.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) })
        else { throw TypingError.unsupported }
        guard let source = CGEventSource(stateID: .privateState) else { throw TypingError.event }
        if physical {
            let strokes = try PhysicalKeyboard.plan(password)
            for stroke in strokes {
                try Task.checkCancellation()
                try PhysicalKeyboard.send(stroke, source: source, target: target)
                try await Task.sleep(for: .milliseconds(intervalMilliseconds))
            }
            return
        }
        for character in password {
            try Task.checkCancellation()
            try target.verify()
            let units = Array(String(character).utf16)
            guard units.count <= 20,
                  let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            else { throw TypingError.event }
            units.withUnsafeBufferPointer { buffer in
                down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                up.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
            down.flags = []
            up.flags = []
            try target.verify()
            down.postToPid(target.pid)
            up.postToPid(target.pid)
            try await Task.sleep(for: .milliseconds(intervalMilliseconds))
        }
    }
}
