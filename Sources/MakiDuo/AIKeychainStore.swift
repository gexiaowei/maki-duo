import Foundation
import MakiDuoCore
import Security

/// Stores OpenAI-compatible API keys securely in macOS Keychain, isolated per endpoint/preset.
public enum AIKeychainStore {
    private static let serviceName = "com.makiduo.editor.ai-credentials"

    public static func readAPIKey(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let str = String(data: data, encoding: .utf8) else {
            return ""
        }
        return str
    }

    public static func hasSavedAPIKey(account: String) -> Bool {
        !readAPIKey(account: account).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static func saveAPIKey(_ rawKey: String, account: String) throws {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]

        if trimmed.isEmpty {
            let status = SecItemDelete(baseQuery as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw AIRuntimeError(L10n.tr("ai.error.keychain_write"))
            }
            return
        }

        let payload = Data(trimmed.utf8)
        let updateAttrs: [String: Any] = [kSecValueData as String: payload]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = payload
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecSuccess {
                return
            }
        }
        throw AIRuntimeError(L10n.tr("ai.error.keychain_write"))
    }
}
