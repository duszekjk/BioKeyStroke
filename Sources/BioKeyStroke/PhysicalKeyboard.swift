import Carbon
import CoreGraphics
import Foundation

struct PhysicalStroke {
    let code: CGKeyCode
    let flags: CGEventFlags
}

@MainActor
enum PhysicalKeyboard {
    static func plan(_ password: String) throws -> [PhysicalStroke] {
        let input = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
        guard let raw = TISGetInputSourceProperty(input, kTISPropertyUnicodeKeyLayoutData) else {
            throw TypingError.unsupported
        }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { throw TypingError.unsupported }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let modifiers: [(UInt32, CGEventFlags)] = [
            (0, []), (UInt32(shiftKey), .maskShift),
            (UInt32(optionKey), .maskAlternate),
            (UInt32(shiftKey | optionKey), [.maskShift, .maskAlternate])
        ]
        var mapping: [String: PhysicalStroke] = [:]
        for (modifier, flags) in modifiers {
            for code in UInt16(0)...UInt16(127) {
                var dead: UInt32 = 0
                var length = 0
                var output = [UniChar](repeating: 0, count: 8)
                let status = output.withUnsafeMutableBufferPointer { buffer in
                    UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown),
                                   (modifier >> 8) & 0xff, UInt32(LMGetKbdType()),
                                   0, &dead, buffer.count, &length, buffer.baseAddress!)
                }
                guard status == noErr, dead == 0, length > 0 else { continue }
                let value = String(decoding: output.prefix(length), as: UTF16.self)
                guard value.count == 1,
                      !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
                      mapping[value] == nil else { continue }
                mapping[value] = PhysicalStroke(code: code, flags: flags)
            }
        }
        return try password.map {
            guard let stroke = mapping[String($0)] else { throw TypingError.unsupported }
            return stroke
        }
    }

    static func send(_ stroke: PhysicalStroke, source: CGEventSource, target: TypingTarget) throws {
        try target.verify()
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: stroke.code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: stroke.code, keyDown: false)
        else { throw TypingError.event }
        down.flags = stroke.flags
        up.flags = stroke.flags
        down.postToPid(target.pid)
        up.postToPid(target.pid)
    }
}
