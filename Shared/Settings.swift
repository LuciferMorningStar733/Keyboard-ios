import UIKit
import Security

/// Host and extension share only settings, clipboard entries and the API credential.
/// No typed-document history is stored.
enum KeyboardSettings {
    static let group = "group.com.rahman.keyboard"
    static var store: UserDefaults {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return .standard }
        return UserDefaults(suiteName: group) ?? .standard
    }
    static var height: Double {
        get { let v = store.double(forKey: "height"); return v == 0 ? 300 : min(420, max(240, v)) }
        set { store.set(min(420, max(240, newValue)), forKey: "height") }
    }
    static var theme: KeyboardTheme {
        get { KeyboardTheme(rawValue: store.string(forKey: "theme") ?? "") ?? .reference }
        set { store.set(newValue.rawValue, forKey: "theme") }
    }
    static var correction: Bool { get { store.object(forKey: "correction") as? Bool ?? true } set { store.set(newValue, forKey: "correction") } }
    static var swipe: Bool { get { store.object(forKey: "swipe") as? Bool ?? true } set { store.set(newValue, forKey: "swipe") } }
    static var popups: Bool { get { store.object(forKey: "popups") as? Bool ?? true } set { store.set(newValue, forKey: "popups") } }
    static var ai: Bool { get { store.bool(forKey: "ai") } set { store.set(newValue, forKey: "ai") } }
    static var model: String { get { store.string(forKey: "model") ?? "gemini-2.5-flash" } set { store.set(newValue, forKey: "model") } }
}

/// Shared keychain access group is resolved from the signed entitlement prefix.
/// Both targets must be re-signed with the same team and access group.
enum APIKeyStore {
    static let accessGroup: String? = {
        // Re-signing tools do not consistently expand custom Info.plist prefixes.
        // Ask Keychain for this installation's default access-group prefix.
        let probe: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "RahmanKeyboard.GroupProbe", kSecAttrAccount as String: "prefix"]
        var add = probe; add[kSecValueData as String] = Data()
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else { return nil }
        var read = probe; read[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let found = SecItemCopyMatching(read as CFDictionary, &result)
        SecItemDelete(probe as CFDictionary)
        guard found == errSecSuccess, let attributes = result as? [String: Any],
              let group = attributes[kSecAttrAccessGroup as String] as? String,
              let prefix = group.split(separator: ".").first else { return nil }
        return String(prefix) + ".com.rahman.keyboard.keys"
    }()

    private static var privateQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "RahmanKeyboard.Gemini", kSecAttrAccount as String: "api-key"]
    }
    private static var sharedQuery: [String: Any] {
        var q = privateQuery
        if let group = accessGroup { q[kSecAttrAccessGroup as String] = group }
        return q
    }
    private static func read(_ query: [String: Any]) -> String? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess, let data = value as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func load() -> String { read(sharedQuery) ?? read(privateQuery) ?? "" }
    private static func write(_ value: String, query: [String: Any]) -> OSStatus {
        let attrs: [String: Any] = [kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound { return SecItemAdd(query.merging(attrs) { _, b in b } as CFDictionary, nil) }
        return status
    }
    @discardableResult static func save(_ value: String) -> OSStatus {
        if value.isEmpty {
            let statuses = [sharedQuery, privateQuery].map { SecItemDelete($0 as CFDictionary) }
            return statuses.first { ![errSecSuccess, errSecItemNotFound, errSecMissingEntitlement].contains($0) } ?? errSecSuccess
        }
        let status = write(value, query: sharedQuery)
        // Free-account signers may remove shared keychain entitlements. Direct
        // keyboard configuration still works in its own protected keychain.
        return status == errSecMissingEntitlement ? write(value, query: privateQuery) : status
    }

}

struct ClipEntry: Codable, Identifiable {
    var id = UUID()
    var text: String
    var pinned = false
    var date = Date()
}
final class ClipboardStore {
    var entries: [ClipEntry] = []
    private let local = UserDefaults.standard
    init() { reload() }
    func reload() {
        let data = local.data(forKey: "clipboard") ?? KeyboardSettings.store.data(forKey: "clipboard")
        entries = data.flatMap { try? JSONDecoder().decode([ClipEntry].self, from: $0) } ?? []
        entries.sort { $0.pinned != $1.pinned ? $0.pinned : $0.date > $1.date }
    }
    func save(shared: Bool) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        local.set(data, forKey: "clipboard")
        if shared { KeyboardSettings.store.set(data, forKey: "clipboard") }
    }
    func add(_ text: String, shared: Bool) {
        let value = String(text.prefix(10000))
        guard !value.isEmpty else { return }
        if let index = entries.firstIndex(where: { $0.text == value }) { entries[index].date = Date() }
        else { entries.insert(ClipEntry(text: value), at: 0) }
        let pinned = entries.filter(\.pinned)
        entries = pinned + entries.filter { !$0.pinned }.sorted { $0.date > $1.date }.prefix(max(0, 50 - pinned.count))
        save(shared: shared)
    }
}
