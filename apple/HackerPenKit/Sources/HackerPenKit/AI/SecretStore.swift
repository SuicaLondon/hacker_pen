import Foundation
import Security

/// Keeps API keys out of ordinary settings files.
public protocol SecretStore: Sendable {
    func secret(for account: String) async throws -> String?
    func setSecret(_ secret: String, for account: String) async throws
    func removeSecret(for account: String) async throws
}

/// Keeps keys on this device. iCloud Keychain does not sync them, and a backup cannot bring them to another device.
public struct KeychainStore: SecretStore {
    struct Failure: Error {
        let status: OSStatus
    }

    private let service: String

    public init(service: String) {
        self.service = service
    }

    @concurrent
    public func secret(for account: String) async throws -> String? {
        var query = query(for: account)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Failure(status: status) }
        return String(data: data, encoding: .utf8)
    }

    @concurrent
    public func setSecret(_ secret: String, for account: String) async throws {
        let data = Data(secret.utf8)
        var status = SecItemUpdate(query(for: account) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query(for: account)
            item[kSecValueData] = data
            item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    @concurrent
    public func removeSecret(for account: String) async throws {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }

    private func query(for account: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            // Uses the same kind of keychain on the Mac as on iPhone and iPad.
            kSecUseDataProtectionKeychain: true,
        ]
    }
}

/// Forgets everything when the app quits. For tests and fixtures.
public actor TemporarySecretStore: SecretStore {
    private var secrets: [String: String]

    public init(_ secrets: [String: String] = [:]) {
        self.secrets = secrets
    }

    public func secret(for account: String) -> String? {
        secrets[account]
    }

    public func setSecret(_ secret: String, for account: String) {
        secrets[account] = secret
    }

    public func removeSecret(for account: String) {
        secrets[account] = nil
    }
}
