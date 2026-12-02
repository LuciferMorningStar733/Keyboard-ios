import UIKit
import Security

/// Host and extension share only settings, clipboard entries and the API credential.
/// No typed-document history is stored.
enum KeyboardSettings {
    static let group = "group.com.rahman.keyboard"
    static var store: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
    static var height: Double {
        get { let v = store.double(forKey: "height"); return v == 0 ? 320 : min(420, max(240, v)) }
        set { store.set(min(420, max(240, newValue)), forKey: "height") }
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
    static var accessGroup: String? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "SharedKeychainGroup") as? String,
              !group.contains("$("), group != "com.rahman.keyboard.keys" else { return nil }
        return group
    }
    static var query: [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "RahmanKeyboard.Gemini", kSecAttrAccount as String: "api-key"]
        if let group = accessGroup { q[kSecAttrAccessGroup as String] = group }
        return q
    }
    static func load() -> String {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess, let data = value as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    @discardableResult static func save(_ value: String) -> OSStatus {
        let q = query
        if value.isEmpty { let status = SecItemDelete(q as CFDictionary); return status == errSecItemNotFound ? errSecSuccess : status }
        let attrs: [String: Any] = [kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound { return SecItemAdd(q.merging(attrs) { _, b in b } as CFDictionary, nil) }
        return status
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
        let data = KeyboardSettings.store.data(forKey: "clipboard") ?? local.data(forKey: "clipboard")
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
