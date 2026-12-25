import Foundation
import Security

/// One key per provider in the login Keychain.
enum Keychain {
    // Dev runs (--live-test, --voice-test, --snapshot…) never touch the user's keys, not even to read:
    // a read from a differently signed binary makes macOS ask for the login password.
    static var disabled = !CommandLine.arguments.contains("--dictation-test") && CommandLine.arguments.dropFirst().contains { $0.hasPrefix("--") } // that one runs as the signed app

    private static let service = "io.github.ahsanfarooq210.yapsmith.ai"

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    /// Yapsmith was called Reword, under two bundle IDs. On the first launch its settings, history and keys come along
    /// once, found by name (`*.reword.plist`, `*.reword.ai`); Reword's last ID wins over the one before it.
    static func migrateOldInstall() {
        let lastID = "io.github.noorxhk.reword"
        let defaults = UserDefaults.standard
        guard !disabled, !defaults.bool(forKey: "migrated") else { return }
        defaults.set(true, forKey: "migrated")
        let prefs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: prefs.path)) ?? []).filter { $0.hasSuffix(".reword.plist") }
        for file in files.sorted(by: { a, b in a == "\(lastID).plist" && a != b }) {
            for (key, value) in defaults.persistentDomain(forName: String(file.dropLast(6))) ?? [:] where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
        // Copied, not moved, so Reword still works if it's kept.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let history = support.appendingPathComponent("Yapsmith/history.json")
        try? FileManager.default.createDirectory(at: history.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: support.appendingPathComponent("Reword/history.json"), to: history) // fails if there's one already
        var found: AnyObject?
        let list: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]
        guard SecItemCopyMatching(list as CFDictionary, &found) == errSecSuccess else { return }
        // Never ask for the login password over this: a key that can't be read quietly is typed in again. This is deprecated,
        // but kSecUseAuthenticationUISkip doesn't stop the login Keychain's prompt, which held up the first launch.
        SecKeychainSetUserInteractionAllowed(false)
        defer { SecKeychainSetUserInteractionAllowed(true) }
        let service = { (item: [String: Any]) in item[kSecAttrService as String] as? String ?? "" }
        for item in (found as? [[String: Any]] ?? []).sorted(by: { a, b in service(a) == "\(lastID).ai" && service(b) != service(a) }) {
            let old = service(item)
            guard old.hasSuffix(".reword.ai"), let account = item[kSecAttrAccount as String] as? String,
                  SecItemCopyMatching(query(account) as CFDictionary, nil) == errSecItemNotFound else { continue } // keep a key that's already here
            let get: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: old, kSecAttrAccount: account, kSecReturnData: true]
            var data: AnyObject?
            if SecItemCopyMatching(get as CFDictionary, &data) == errSecSuccess, let data = data as? Data {
                save(String(decoding: data, as: UTF8.self), for: account)
            }
        }
    }

    static func read(_ account: String) -> String {
        guard !disabled else { return "" }
        var query = query(account)
        query[kSecReturnData] = true
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ value: String, for account: String) {
        guard !disabled else { return }
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return }
        var item = query(account)
        item[kSecValueData] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
}
