import Foundation
import Security

nonisolated protocol SessionVault: Sendable {
    func load() -> StoredSession?
    func save(_ s: StoredSession) throws
    func delete()
}

nonisolated struct KeychainError: Error, Equatable {
    let status: OSStatus
}

/// Stores the session (user and Firebase refresh token) as one generic password item.
nonisolated struct KeychainVault: SessionVault {
    let service: String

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
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(StoredSession.self, from: data)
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

    func delete() {
        SecItemDelete(match as CFDictionary)
    }
}
