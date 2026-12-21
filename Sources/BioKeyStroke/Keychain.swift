import Foundation
import Security
import LocalAuthentication

enum VaultError: LocalizedError {
    case status(OSStatus)
    case invalidData
    case unavailable
    var errorDescription: String? {
        switch self {
        case .status(let status):
            if status == errSecMissingEntitlement {
                return "Keychain error -34018: missing signing entitlement or provisioning profile."
            }
            return "Keychain error \(status): \(SecCopyErrorMessageString(status, nil) as String? ?? "Unknown error")"
        case .invalidData: return "Invalid or empty profile data."
        case .unavailable: return "Touch ID is unavailable or authentication did not succeed."
        }
    }
}
@MainActor
enum Vault {
    private static let service = "com.duszekjk.biokeystroke"
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: id.uuidString,
         kSecUseDataProtectionKeychain as String: true,
         kSecAttrSynchronizable as String: false]
    }
    static func authenticate(_ reason: String) async throws -> LAContext {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        context.touchIDAuthenticationAllowableReuseDuration = 0
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
              context.biometryType == .touchID else { if let error { throw error }; throw VaultError.unavailable }
        guard try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) else { throw VaultError.unavailable }
        return context
    }
    static func read(_ id: UUID) async throws -> Data {
        let context = try await authenticate("Access saved password")
        defer { context.invalidate() }
        var q = query(id)
        q[kSecUseAuthenticationContext as String] = context
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        guard status == errSecSuccess else { throw VaultError.status(status) }
        guard let data = result as? Data else { throw VaultError.invalidData }
        return data
    }
    static func add(_ id: UUID, secret: Data) async throws {
        let context = try await authenticate("Add saved password")
        defer { context.invalidate() }
        var error: Unmanaged<CFError>?
        guard let control = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, &error) else { throw VaultError.unavailable }
        var q = query(id)
        q[kSecAttrAccessControl as String] = control
        q[kSecValueData as String] = secret
        q[kSecUseAuthenticationContext as String] = context
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw VaultError.status(status) }
    }
    static func replace(_ id: UUID, secret: Data) async throws {
        let context = try await authenticate("Replace saved password")
        defer { context.invalidate() }
        var q = query(id)
        q[kSecUseAuthenticationContext as String] = context
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: secret] as CFDictionary)
        guard status == errSecSuccess else { throw VaultError.status(status) }
    }
    static func remove(_ id: UUID) async throws {
        let context = try await authenticate("Delete saved password")
        defer { context.invalidate() }
        var q = query(id)
        q[kSecUseAuthenticationContext as String] = context
        let status = SecItemDelete(q as CFDictionary)
        guard status == errSecSuccess else { throw VaultError.status(status) }
    }
}
