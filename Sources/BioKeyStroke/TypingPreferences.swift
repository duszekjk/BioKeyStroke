import Foundation

enum TypingBackend: String, Codable, CaseIterable, Identifiable {
    case physical, unicode
    var id: String { rawValue }
    var title: String { self == .physical ? "Physical keycodes" : "Unicode events" }
}

struct TypingPreferences: Codable, Equatable {
    var backend: TypingBackend = .physical
    var intervalMilliseconds: Int = 20
    var functionKey: Int = 6

    var valid: Bool {
        (5...250).contains(intervalMilliseconds) && (1...12).contains(functionKey)
    }
}
