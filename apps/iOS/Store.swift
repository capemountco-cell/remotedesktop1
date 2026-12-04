import Foundation
import Security
import UIKit

/// A Mac this iPhone has paired with.
struct SavedMac: Codable, Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var deskID: String
    var addresses: [String]
    var port: UInt16
    var macAddress: String?
    var model: String?
    var osVersion: String?
    var appVersion: String?
    var lastConnected: Date?

    var symbol: String {
        let m = (model ?? "").lowercased()
        if m.contains("book") { return "laptopcomputer" }
        if m.contains("imac") { return "desktopcomputer" }
        if m.contains("mini") || m.contains("macmini") { return "macmini" }
        if m.contains("studio") { return "macstudio" }
        return "desktopcomputer"
    }
}

enum Keychain {
    private static let service = "app.desk.remote.keys"

    static func set(_ data: Data, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    static func delete(_ account: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}

/// Random per-install identity this iPhone presents to Macs (and to the Desk server for rate limiting).
enum DeviceIdentity {
    static var id: String {
        if let d = Keychain.get("device-id"), let s = String(data: d, encoding: .utf8) { return s }
        let s = UUID().uuidString
        Keychain.set(Data(s.utf8), for: "device-id")
        return s
    }

    static var name: String {
        let custom = UserDefaults.standard.string(forKey: Prefs.deviceName) ?? ""
        return custom.isEmpty ? UIDevice.current.name : custom
    }
}

enum Prefs {
    static let deviceName = "deviceName"
    static let sensitivity = "trackpadSensitivity"
    static let naturalScroll = "naturalScroll"
    static let haptics = "haptics"
    static let qualityPreset = "qualityPreset"
    static let fillScreen = "fillScreen"
    static let hardwareKeyboard = "hardwareKeyboard"
    static let voiceReplies = "voiceReplies"
    static let shareScreenWithAI = "shareScreenWithAI"
    static let onboarded = "onboarded"
    static let phoneDisplay = "phoneDisplay"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            sensitivity: 1.2, naturalScroll: true, haptics: true, qualityPreset: 1, fillScreen: false,
            hardwareKeyboard: true, voiceReplies: true, shareScreenWithAI: true, phoneDisplay: false,
        ])
    }
}

/// Saved Macs, persisted as JSON in Application Support; device keys live in the Keychain.
final class MacStore: ObservableObject {
    static let shared = MacStore()
    @Published private(set) var macs: [SavedMac] = []

    private var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("macs.json")
    }

    init() {
        if let d = try? Data(contentsOf: url), let m = try? JSONDecoder().decode([SavedMac].self, from: d) { macs = m }
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(macs) { try? d.write(to: url, options: [.atomic, .completeFileProtection]) }
    }

    func upsert(_ mac: SavedMac) {
        if let i = macs.firstIndex(where: { $0.id == mac.id }) { macs[i] = mac } else { macs.append(mac) }
        macs.sort { ($0.lastConnected ?? .distantPast) > ($1.lastConnected ?? .distantPast) }
        persist()
    }

    func rename(_ mac: SavedMac, to name: String) {
        var m = mac
        m.name = name.trimmingCharacters(in: .whitespaces).isEmpty ? mac.name : name
        upsert(m)
    }

    func remove(_ mac: SavedMac) {
        macs.removeAll { $0.id == mac.id }
        Keychain.delete(keyAccount(mac.id))
        GeekSquadStore.delete(macID: mac.id)
        persist()
    }

    func keyAccount(_ id: String) -> String { "mac-key-\(id)" }
    func deviceKey(for mac: SavedMac) -> Data? { Keychain.get(keyAccount(mac.id)) }
    func setDeviceKey(_ key: Data, for id: String) { Keychain.set(key, for: keyAccount(id)) }
}

/// The last screen seen from each Mac, shown on its card so you recognise it at a glance.
enum MacSnapshot {
    private static var folder: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func url(_ id: String) -> URL {
        folder.appendingPathComponent(id.filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".jpg")
    }

    static func save(_ jpeg: Data, for id: String) {
        try? jpeg.write(to: url(id), options: .atomic)
    }

    static func image(for id: String) -> UIImage? { UIImage(contentsOfFile: url(id).path) }

    static func remove(for id: String) { try? FileManager.default.removeItem(at: url(id)) }
}
