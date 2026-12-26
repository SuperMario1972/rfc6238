import Foundation
import Security

/// Stores each account as one Keychain item. Items are readable only while the device is unlocked,
/// and never leave it: they are not synced to iCloud or restored to another device.
struct KeychainStorage {
    struct KeychainError: LocalizedError {
        let status: OSStatus

        var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
        }
    }

    let service: String

    func loadAll() throws -> [Data] {
        // Data can't be combined with kSecMatchLimitAll for password items on every platform,
        // so list the keys first and then read each item.
        var query = baseQuery
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        query[kSecReturnAttributes as String] = true

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else { throw KeychainError(status: status) }

        let items = result as? [[String: Any]] ?? []
        return try items
            .compactMap { $0[kSecAttrAccount as String] as? String }
            .map(load)
    }

    func save(_ data: Data, key: String) throws {
        var query = baseQuery
        query[kSecAttrAccount as String] = key
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete(key: String) throws {
        var query = baseQuery
        query[kSecAttrAccount as String] = key

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }

    private func load(key: String) throws -> Data {
        var query = baseQuery
        query[kSecAttrAccount as String] = key
        query[kSecReturnData as String] = true

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError(status: status)
        }
        return data
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
    }
}
