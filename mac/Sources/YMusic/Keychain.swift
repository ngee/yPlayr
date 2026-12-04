import Foundation
import Security

/// Stores the YouTube API key in the macOS Keychain (never in source code).
@MainActor
final class KeyStore: ObservableObject {
    @Published private(set) var apiKey: String

    private static let service = "com.slubach.ymusic"
    private static let account = "youtube-api-key"

    init() { apiKey = Self.read() ?? "" }

    /// Last problem while saving (nil when everything worked); shown next to the key field.
    @Published private(set) var saveError: String?

    func save(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: Self.account
        ]
        saveError = nil
        if trimmed.isEmpty {
            let st = SecItemDelete(base as CFDictionary)
            if st != errSecSuccess && st != errSecItemNotFound { saveError = Self.message(st) }
            apiKey = Self.read() ?? ""
            return
        }
        let data = Data(trimmed.utf8)
        // Replace in place first (works when an older build created the entry), otherwise add a fresh one.
        var st = SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if st == errSecItemNotFound {
            var add = base; add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly   // not copied to other devices or backups
            st = SecItemAdd(add as CFDictionary, nil)
        } else if st != errSecSuccess {
            SecItemDelete(base as CFDictionary)
            var add = base; add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            st = SecItemAdd(add as CFDictionary, nil)
        }
        if st != errSecSuccess { saveError = Self.message(st) }
        // Trust what is really stored, so the app never shows a key that was not saved.
        apiKey = Self.read() ?? ""
        if saveError == nil && apiKey != trimmed { saveError = "The key could not be stored in the Keychain." }
    }

    private static func message(_ status: OSStatus) -> String {
        let text = SecCopyErrorMessageString(status, nil) as String? ?? "error \(status)"
        return "Keychain: \(text)"
    }

    private static func read() -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}
