import AppKit
import ApplicationServices
import Foundation

enum TypingError: Error {
    case permission, target, unsupported, event
}

@MainActor
struct TypingTarget {
    let pid: pid_t
    let element: AXUIElement

    static func capture() throws -> Self {
        guard AXIsProcessTrusted() else { throw TypingError.permission }
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { throw TypingError.target }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(root, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { throw TypingError.target }
        return Self(pid: app.processIdentifier, element: value as! AXUIElement)
    }

    func verify() throws {
        let current = try Self.capture()
        guard current.pid == pid, CFEqual(current.element, element) else { throw TypingError.target }
    }
}

@MainActor
enum PasswordTyping {
    // Unicode events are an initial backend; remote desktops may require physical keycodes.
    static func type(_ id: UUID, into target: TypingTarget) async throws {
        var data = try await Vault.read(id)
        defer { data.resetBytes(in: 0..<data.count) }
        try target.verify()
        guard let password = String(data: data, encoding: .utf8),
              !password.isEmpty,
              !password.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || CharacterSet.newlines.contains($0) })
        else { throw TypingError.unsupported }
        guard let source = CGEventSource(stateID: .privateState) else { throw TypingError.event }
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
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
