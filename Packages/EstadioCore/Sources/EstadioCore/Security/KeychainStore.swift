import Foundation
import Security

public protocol CredentialStoring: Sendable {
    func savePassword(_ password: String, forServerID id: UUID) throws
    func loadPassword(forServerID id: UUID) throws -> String?
    func deletePassword(forServerID id: UUID) throws
}

public enum KeychainError: Error, LocalizedError, Sendable {
    case unexpectedStatus(OSStatus)
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            "Error de Keychain (código \(status))."
        case .encodingFailed:
            "No se pudo codificar la contraseña."
        }
    }
}

public final class KeychainStore: CredentialStoring, @unchecked Sendable {
    private let service: String

    public init(service: String = "com.estadiotv.xtream") {
        self.service = service
    }

    public func savePassword(_ password: String, forServerID id: UUID) throws {
        guard let data = password.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }
        let account = id.uuidString
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    public func loadPassword(forServerID id: UUID) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError.unexpectedStatus(status)
        }
        return String(data: data, encoding: .utf8)
    }

    public func deletePassword(forServerID id: UUID) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: id.uuidString
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }
}

/// Implementación en memoria segura para tests unitarios y SwiftUI Previews.
public final class InMemoryCredentialStore: CredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [UUID: String] = [:]

    public init() {}

    public func savePassword(_ password: String, forServerID id: UUID) throws {
        lock.withLock { storage[id] = password }
    }

    public func loadPassword(forServerID id: UUID) throws -> String? {
        lock.withLock { storage[id] }
    }

    public func deletePassword(forServerID id: UUID) throws {
        _ = lock.withLock { storage.removeValue(forKey: id) }
    }
}
