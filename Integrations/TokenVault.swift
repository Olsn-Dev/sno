import Foundation
import Security

/// Where a key or a private link is kept: the macOS keychain, never synced, never in UserDefaults or a file.
struct TokenVault: Sendable {
    var load: @Sendable () -> String?
    var save: @Sendable (String) -> Bool
    var delete: @Sendable () -> Void

    static func keychain(service: String, account: String) -> TokenVault {
        @Sendable func query() -> [CFString: Any] {
            [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        }
        return TokenVault(load: {
            var found: CFTypeRef?
            let search = query().merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
            guard SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess,
                  let data = found as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }, save: { token in
            SecItemDelete(query() as CFDictionary)
            let item = query().merging([kSecValueData: Data(token.utf8)]) { $1 }
            return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
        }, delete: {
            SecItemDelete(query() as CFDictionary)
        })
    }

    /// Used by tests.
    static func memory() -> TokenVault {
        final class Box: @unchecked Sendable { var token: String? }
        let box = Box()
        return TokenVault(load: { box.token }, save: { box.token = $0; return true }, delete: { box.token = nil })
    }
}
