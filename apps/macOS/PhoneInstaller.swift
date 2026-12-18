import Foundation
import AppKit
import Security

/// Puts Desk for iPhone on the user's iPhone from this Mac, signed with their own Apple ID, and keeps it there:
/// it fetches the newest Desk.ipa on its own, renews the free 7-day signing before it runs out,
/// and installs updates, whenever the iPhone is reachable (by cable, or Wi-Fi after the first time).
/// The work is done by the bundled `desk-installer` (adapted from Sideload).
@MainActor
final class PhoneInstaller: ObservableObject {
    static let shared = PhoneInstaller()

    enum Phase: Equatable { case idle, working, needsCode(String), done, failed(String) }

    struct Device: Equatable, Identifiable {
        let udid: String
        let name: String
        let usb: Bool
        var id: String { udid }
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var status = ""
    @Published private(set) var progress: Double?
    @Published private(set) var devices: [Device] = []
    @Published private(set) var latestReady = false
    @Published private(set) var downloading = false
    /// Started by the app itself (renew/update), not by a click.
    @Published private(set) var automatic = false

    @Published var appleID: String { didSet { defaults.set(appleID, forKey: Keys.appleID) } }
    @Published var autoKeep: Bool { didSet { defaults.set(autoKeep, forKey: Keys.autoKeep) } }

    static let ipaURL = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/storage/v1/object/public/desk-downloads/Desk.ipa")!
    /// A free Apple ID's signing lasts 7 days; renew with a day or two to spare.
    static let renewAfter: TimeInterval = 5 * 86_400
    static let expiresAfter: TimeInterval = 7 * 86_400

    private let defaults = UserDefaults.standard
    private enum Keys {
        static let appleID = "phone.appleID", autoKeep = "phone.autoKeep"
        static let installedAt = "phone.installedAt", installedTag = "phone.installedTag"
        static let installedVersion = "phone.installedVersion", udid = "phone.udid", deviceName = "phone.deviceName"
        static let latestTag = "phone.latestTag"
    }

    private var process: Process?
    private var input: FileHandle?
    private var timer: Timer?
    private var pendingTag: String?

    private init() {
        appleID = defaults.string(forKey: Keys.appleID) ?? ""
        autoKeep = defaults.object(forKey: Keys.autoKeep) as? Bool ?? true
        latestReady = FileManager.default.fileExists(atPath: ipaFile.path)
    }

    // MARK: What's on the iPhone

    var installedAt: Date? { defaults.object(forKey: Keys.installedAt) as? Date }
    var installedVersion: String? { defaults.string(forKey: Keys.installedVersion) }
    var installedDeviceName: String? { defaults.string(forKey: Keys.deviceName) }
    var hasInstalled: Bool { installedAt != nil }
    var expiresAt: Date? { installedAt.map { $0.addingTimeInterval(Self.expiresAfter) } }
    var updateAvailable: Bool {
        guard hasInstalled, let latest = defaults.string(forKey: Keys.latestTag) else { return false }
        return latest != defaults.string(forKey: Keys.installedTag)
    }
    var needsRenewal: Bool { installedAt.map { Date().timeIntervalSince($0) > Self.renewAfter } ?? false }
    var hasPassword: Bool { appleID.contains("@") && PhonePasswordStore.load(appleID) != nil }
    var engineAvailable: Bool { engineURL != nil }
    /// The iPhone Desk was installed on, if this Mac can reach it right now.
    var knownDeviceReachable: Bool {
        guard let udid = defaults.string(forKey: Keys.udid) else { return false }
        return devices.contains { $0.udid == udid }
    }

    private var engineURL: URL? { Bundle.main.url(forResource: "desk-installer", withExtension: nil) }
    private var ipaFile: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Desk", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Desk-iPhone.ipa")
    }

    // MARK: Background upkeep

    /// Checks every few minutes for a reachable iPhone, a newer Desk, or a signing about to run out.
    func start() {
        guard timer == nil else { return }
        Task { await tick() }
        timer = Timer.scheduledTimer(withTimeInterval: 5 * 60, repeats: true) { [weak self] _ in
            Task { await self?.tick() }
        }
    }

    func tick() async {
        await refreshDevices()
        await fetchLatest()
        guard autoKeep, hasInstalled, hasPassword, phase != .working, knownDeviceReachable else { return }
        if case .needsCode = phase { return }
        if needsRenewal || updateAvailable {
            install(automatic: true)
        }
    }

    // MARK: The newest Desk

    /// Downloads Desk.ipa when the server has a newer one (by ETag); otherwise does nothing.
    func fetchLatest() async {
        guard !downloading else { return }
        downloading = true
        defer { downloading = false }
        var head = URLRequest(url: Self.ipaURL)
        head.httpMethod = "HEAD"
        head.cachePolicy = .reloadIgnoringLocalCacheData
        guard let headResult = try? await URLSession.shared.data(for: head),
              let http = headResult.1 as? HTTPURLResponse, http.statusCode == 200 else { return }
        let tag = http.value(forHTTPHeaderField: "ETag") ?? http.value(forHTTPHeaderField: "Last-Modified") ?? ""
        if tag == defaults.string(forKey: Keys.latestTag), FileManager.default.fileExists(atPath: ipaFile.path) {
            latestReady = true
            return
        }
        guard let download = try? await URLSession.shared.download(from: Self.ipaURL),
              (download.1 as? HTTPURLResponse)?.statusCode == 200 else { return }
        let tmp = download.0
        try? FileManager.default.removeItem(at: ipaFile)
        guard (try? FileManager.default.moveItem(at: tmp, to: ipaFile)) != nil else { return }
        defaults.set(tag, forKey: Keys.latestTag)
        latestReady = true
        objectWillChange.send()
    }

    // MARK: iPhones

    func refreshDevices() async {
        guard let engine = engineURL else { return }
        let data = await Task.detached { () -> Data in
            let p = Process()
            p.executableURL = engine
            p.arguments = ["devices"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return Data() }
            let d = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return d
        }.value
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["devices"] as? [[String: Any]] else { devices = []; return }
        devices = list.compactMap { d in
            guard let udid = d["udid"] as? String else { return nil }
            return Device(udid: udid, name: d["name"] as? String ?? "iPhone", usb: d["usb"] as? Bool ?? false)
        }
    }

    // MARK: Installing

    func signIn(appleID: String, password: String) {
        let email = appleID.trimmingCharacters(in: .whitespaces)
        self.appleID = email
        PhonePasswordStore.save(password, for: email)
        objectWillChange.send()
    }

    func signOut() {
        PhonePasswordStore.delete(appleID)
        appleID = ""
        objectWillChange.send()
    }

    /// Installs (or renews, or updates) Desk on the iPhone.
    func install(automatic: Bool = false) {
        guard phase != .working else { return }
        guard let engine = engineURL else {
            phase = .failed("This copy of Desk is missing its iPhone installer. Download Desk for Mac again.")
            return
        }
        guard let password = PhonePasswordStore.load(appleID) else {
            phase = .failed("Sign in with your Apple ID first.")
            return
        }
        self.automatic = automatic
        phase = .working
        status = "Getting the newest Desk…"
        progress = nil
        Task {
            await fetchLatest()
            guard FileManager.default.fileExists(atPath: ipaFile.path) else {
                phase = .failed("Couldn't download Desk for iPhone. Check your internet connection and try again.")
                return
            }
            pendingTag = defaults.string(forKey: Keys.latestTag)
            run(engine: engine, password: password)
        }
    }

    private func run(engine: URL, password: String) {
        let p = Process()
        p.executableURL = engine
        var args = ["install", ipaFile.path]
        if let udid = defaults.string(forKey: Keys.udid), devices.contains(where: { $0.udid == udid }) { args.append(udid) }
        p.arguments = args
        let stdin = Pipe(), stdout = Pipe()
        p.standardInput = stdin
        p.standardOutput = stdout
        p.standardError = FileHandle.nullDevice
        input = stdin.fileHandleForWriting
        process = p

        var buffer = Data()
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            buffer.append(chunk)
            while let nl = buffer.firstIndex(of: 0x0A) {
                let line = buffer.subdata(in: buffer.startIndex..<nl)
                buffer.removeSubrange(buffer.startIndex...nl)
                Task { @MainActor in self?.handle(line) }
            }
        }
        p.terminationHandler = { [weak self] proc in
            Task { @MainActor in
                guard let self else { return }
                stdout.fileHandleForReading.readabilityHandler = nil
                if case .working = self.phase, proc.terminationStatus != 0 {
                    self.phase = .failed("Install stopped. Make sure your iPhone is connected and unlocked, then try again.")
                }
            }
        }
        do {
            try p.run()
            send(["apple_id": appleID, "password": password])
        } catch {
            phase = .failed("Couldn't start the installer: \(error.localizedDescription)")
        }
    }

    func submit(code: String) {
        phase = .working
        status = "Checking the code…"
        send(["code": code])
    }

    func resendCode() { send(["resend": true]) }

    func cancel() {
        process?.terminate()
        phase = .idle
        status = ""
        progress = nil
    }

    func dismissResult() { if phase != .working { phase = .idle } }

    private func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        input?.write(data + Data([0x0A]))
    }

    private func handle(_ line: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let event = obj["event"] as? String else { return }
        switch event {
        case "status":
            status = obj["text"] as? String ?? status
        case "progress":
            if let v = obj["value"] as? Double { progress = min(1, max(0, v > 1 ? v / 100 : v)) }
        case "code":
            phase = .needsCode(obj["to"] as? String ?? "your Apple devices")
            // A renewal running on its own needs the person: bring Desk forward.
            if automatic { NSApp.activate(ignoringOtherApps: true) }
        case "done":
            let udid = obj["udid"] as? String
            defaults.set(Date(), forKey: Keys.installedAt)
            defaults.set(obj["version"] as? String, forKey: Keys.installedVersion)
            defaults.set(pendingTag, forKey: Keys.installedTag)
            if let udid {
                defaults.set(udid, forKey: Keys.udid)
                if let name = devices.first(where: { $0.udid == udid })?.name { defaults.set(name, forKey: Keys.deviceName) }
            }
            progress = 1
            phase = .done
        case "error":
            phase = .failed(obj["message"] as? String ?? "Something went wrong.")
        default:
            break
        }
    }
}

/// The Apple ID password is kept in this Mac's Keychain, so renewing every week needs no typing.
enum PhonePasswordStore {
    private static let service = "Desk Apple ID"

    static func load(_ account: String) -> String? {
        guard !account.isEmpty else { return nil }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete(_ account: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }

    static func save(_ password: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(password.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}
