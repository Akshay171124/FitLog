import Foundation
import Security
import os

nonisolated protocol SessionVault: Sendable {
    func load() -> StoredSession?
    func save(_ s: StoredSession) throws
    func delete() throws
}

nonisolated struct KeychainError: Error, Equatable {
    let status: OSStatus
}

/// Stores the session (user and Firebase refresh token) as one generic password item.
nonisolated struct KeychainVault: SessionVault {
    let service: String

    private var log: Logger { Logger(subsystem: Bundle.main.bundleIdentifier ?? "FitLog", category: "Keychain") }

    private var match: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "session"]
    }

    func load() -> StoredSession? {
        var query = match
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = out as? Data else {
            log.error("Keychain read failed, status \(status)")
            return nil
        }
        do {
            return try JSONDecoder().decode(StoredSession.self, from: data)
        } catch {
            log.error("Keychain item could not be decoded")
            return nil
        }
    }

    func save(_ s: StoredSession) throws {
        let data = try JSONEncoder().encode(s)
        let update = SecItemUpdate(match as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw KeychainError(status: update) }
        var add = match
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() throws {
        let status = SecItemDelete(match as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}
