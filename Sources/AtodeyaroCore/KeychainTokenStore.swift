#if canImport(Security)
import Foundation
import Security

/// Keeps the token in the login keychain, one item per server address, on this Mac only (no iCloud sync).
public struct KeychainTokenStore: TokenStore {
    private let service: String

    public init(service: String) {
        self.service = service
    }

    private func query(_ origin: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: origin,
        ]
    }

    public func token(for origin: String) -> String? {
        var query = query(origin)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ token: String, for origin: String) -> Bool {
        remove(for: origin)
        var item = query(origin)
        item[kSecAttrLabel] = "あとでやろメモ"
        item[kSecValueData] = Data(token.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    public func remove(for origin: String) {
        SecItemDelete(query(origin) as CFDictionary)
    }
}
#endif
