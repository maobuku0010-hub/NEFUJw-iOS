import Foundation
import Security

struct SavedAccount: Codable, Identifiable, Hashable {
    var account: String
    var password: String
    var updatedAt: Date = Date()

    var id: String { account }
}

/// 账号密码只保存在本机 Keychain（ThisDeviceOnly），不上传任何服务器。
enum KeychainStore {
    private static let service = "com.example.nefujw.accounts"
    private static let itemAccount = "accounts"

    // 旧版单账号条目，用于读取后迁移。
    private static let legacyService = "com.example.nefujw.account"
    private static let legacyAccount = "jwxt"

    static func loadAccounts() -> [SavedAccount] {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data,
           let list = try? JSONDecoder().decode([SavedAccount].self, from: data) {
            return list
        }

        // 迁移旧版 "account\npassword"。
        let legacyQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: legacyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var legacyItem: CFTypeRef?
        if SecItemCopyMatching(legacyQuery as CFDictionary, &legacyItem) == errSecSuccess,
           let data = legacyItem as? Data,
           let text = String(data: data, encoding: .utf8) {
            let parts = text.split(separator: "\n", maxSplits: 1).map(String.init)
            if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
                let migrated = [SavedAccount(account: parts[0], password: parts[1])]
                if saveAccounts(migrated) {
                    deleteLegacy()
                }
                return migrated
            }
        }
        return []
    }

    @discardableResult
    static func saveAccounts(_ accounts: [SavedAccount]) -> Bool {
        guard let data = try? JSONEncoder().encode(accounts) else { return false }
        deleteAccounts()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    /// 登录成功后保存/覆盖同一账号。
    @discardableResult
    static func save(account: String, password: String) -> [SavedAccount] {
        let name = account.trimmed
        guard !name.isEmpty, !password.isEmpty else { return loadAccounts() }
        var list = loadAccounts().filter { $0.account != name }
        list.append(SavedAccount(account: name, password: password, updatedAt: Date()))
        list.sort { $0.updatedAt > $1.updatedAt }
        saveAccounts(list)
        return list
    }

    @discardableResult
    static func remove(account: String) -> [SavedAccount] {
        let list = loadAccounts().filter { $0.account != account }
        saveAccounts(list)
        return list
    }

    static func clear() {
        deleteAccounts()
        deleteLegacy()
    }

    /// 兼容旧接口：返回最近保存的账号。
    static func load() -> (account: String, password: String)? {
        guard let first = loadAccounts().sorted(by: { $0.updatedAt > $1.updatedAt }).first else { return nil }
        return (first.account, first.password)
    }

    private static func deleteAccounts() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: itemAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static func deleteLegacy() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecAttrAccount as String: legacyAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
