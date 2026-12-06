import Foundation
import Security

/// 凭据只进 Keychain，绝不进 SwiftData、日志、仓库。
/// 一个账号目前只存一个凭据：QQ 授权码 / Gmail 应用专用密码，
/// IMAP 和 SMTP 共用（两家都是同一份授权码/应用专用密码）。
/// Outlook 走 OAuth2，另存 access token / refresh token / 到期时间。
enum KeychainStore {
    enum CredentialKind: String, Sendable {
        /// 收发信共用的密码类凭据（QQ 授权码、Gmail 应用专用密码）。
        case password
        /// Outlook OAuth2 access token。
        case oauthAccessToken
        /// Outlook OAuth2 refresh token。
        case oauthRefreshToken
        /// Outlook OAuth2 access token 到期时间（Unix 秒，数字字符串）。
        case oauthTokenExpiry
    }

    enum KeychainError: Error {
        case saveFailed(OSStatus)
        case fetchFailed(OSStatus)
        case deleteFailed(OSStatus)
        case invalidData
    }

    private static let service = "com.z1859741z.mailapp.credentials"

    /// 保存凭据。已存在则覆盖。
    static func save(secret: String, accountId: UUID, kind: CredentialKind) throws {
        guard let data = secret.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key(accountId: accountId, kind: kind),
            kSecValueData as String: data,
        ]
        var status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let attributes: [String: Any] = [kSecValueData as String: data]
            status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        guard status == errSecSuccess else {
            throw KeychainError.saveFailed(status)
        }
    }

    /// 取凭据。没有返回 nil。
    static func fetch(accountId: UUID, kind: CredentialKind) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key(accountId: accountId, kind: kind),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw KeychainError.fetchFailed(status)
        }
        guard let data = result as? Data, let secret = String(data: data, encoding: .utf8) else {
            throw KeychainError.invalidData
        }
        return secret
    }

    /// 删除凭据。不存在也算成功。
    static func delete(accountId: UUID, kind: CredentialKind) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key(accountId: accountId, kind: kind),
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.deleteFailed(status)
        }
    }

    /// 删除一个账号的全部凭据。
    static func deleteAll(accountId: UUID) throws {
        try delete(accountId: accountId, kind: .password)
        try delete(accountId: accountId, kind: .oauthAccessToken)
        try delete(accountId: accountId, kind: .oauthRefreshToken)
        try delete(accountId: accountId, kind: .oauthTokenExpiry)
    }

    private static func key(accountId: UUID, kind: CredentialKind) -> String {
        "\(accountId.uuidString):\(kind.rawValue)"
    }
}
