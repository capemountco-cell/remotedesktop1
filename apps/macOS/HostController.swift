import AppKit
import Combine
import CryptoKit
import Network

struct TrustedDevice: Codable, Identifiable, Equatable {
    var id: String          // device ID chosen by the iPhone
    var name: String
    var key: Data           // 32-byte long-term key
    var pairedAt: Date
    var lastSeen: Date?
}

struct ActivityEntry: Identifiable, Equatable {
    let id = UUID()
    let date = Date()
    let device: String
    let title: String
    let detail: String
    let ok: Bool
}

/// Persistent host identity: Desk ID, registry secret, trusted iPhones. Stored with 0600 permissions.
struct HostIdentity: Codable {
    var deskID: String
    var registrySecret: String
    var trusted: [TrustedDevice]

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Desk", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("identity.json")
    }

    static func load() -> HostIdentity {
        if let d = try? Data(contentsOf: fileURL), let id = try? JSONDecoder().decode(HostIdentity.self, from: d) { return id }
        let fresh = HostIdentity(deskID: DeskID.generate(),
                                 registrySecret: Handshake.randomBytes(32).base64EncodedString(), trusted: [])
        fresh.save()
        return fresh
    }

    func save() {
        guard let d = try? JSONEncoder().encode(self) else { return }
        try? d.write(to: HostIdentity.fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: HostIdentity.fileURL.path)
    }
}

/// The Mac side of Desk: listens for iPhones, authenticates them, and owns their sessions.
final class HostController: ObservableObject, HostAuthenticator {
    static let shared = HostController()
    /// Settings shows as a sheet inside Desk's window, not a window of its own.
    @Published var showSettings = false

    @Published private(set) var deskID: String
    @Published private(set) var pairCode = PairCode.generate()
    @Published private(set) var addresses: [String] = []
    @Published private(set) var port: UInt16 = deskDefaultPort
    @Published private(set) var listening = false
    @Published private(set) var listenerError: String?
    @Published private(set) var sessions: [HostSession] = []
    @Published private(set) var trusted: [TrustedDevice] = []
    @Published private(set) var activity: [ActivityEntry] = []
    @Published private(set) var screenPermission = ScreenStreamer.hasPermission
    @Published private(set) var accessibilityPermission = InputInjector.isTrusted
    /// An iPhone is connected but no picture is reaching it (usually Screen Recording that needs fixing).
    @Published var screenStalled = false
    /// Permissions Desk started over (after an update, or from a Fix button). Granting them takes effect after a restart.
    @Published var permissionsStartedOver: [DeskPermission] = []
    @Published private(set) var registryStatus = "Not published yet"
    @Published private(set) var pairingLockedUntil: Date?

    @Published var allowAICommands: Bool { didSet { defaults.set(allowAICommands, forKey: "allowAICommands") } }
    /// How Desk keeps this Mac awake. Change it with `setAwakeMode(_:)`.
    @Published private(set) var awakeMode: AwakeMode = .system
    @Published var startAtLogin = LoginItem.enabled {
        didSet { if startAtLogin != LoginItem.enabled { LoginItem.set(startAtLogin) } }
    }
    @Published var publishDeskID: Bool { didSet { defaults.set(publishDeskID, forKey: "publishDeskID"); registerSoon() } }

    private let defaults = UserDefaults.standard
    private var identity: HostIdentity
    private var listener: NWListener?
    private var limiter = AttemptLimiter()
    private let lock = NSLock()
    private var timers: [Timer] = []
    private var pathMonitor = NWPathMonitor()

    var pairingPayload: PairingPayload {
        PairingPayload(name: MacSystem.hostName, deskID: deskID, addresses: addresses, port: port, code: pairCode)
    }

    private init() {
        identity = HostIdentity.load()
        deskID = identity.deskID
        trusted = identity.trusted
        defaults.register(defaults: ["allowAICommands": true, "keepAwake": true, "publishDeskID": true])
        allowAICommands = defaults.bool(forKey: "allowAICommands")
        // Older versions stored a plain on/off.
        awakeMode = defaults.string(forKey: "awakeMode").flatMap(AwakeMode.init(rawValue:))
            ?? (defaults.bool(forKey: "keepAwake") ? .system : .off)
        publishDeskID = defaults.bool(forKey: "publishDeskID")
        HostIdentityName.current = MacSystem.hostName
        HostIdentityName.deskID = identity.deskID
    }

    /// Switches the keep-awake mode. Lid-closed asks for the Mac password; if that's cancelled the old mode stays.
    func setAwakeMode(_ mode: AwakeMode) {
        let previous = awakeMode
        guard mode != previous else { return }
        if mode == .lidClosed || previous == .lidClosed {
            // The password prompt blocks, so don't hold up the menu bar.
            DispatchQueue.global(qos: .userInitiated).async {
                let ok = KeepAwake.apply(mode, previous: previous)
                DispatchQueue.main.async {
                    if ok { self.awakeMode = mode; self.defaults.set(mode.rawValue, forKey: "awakeMode") }
                    else { KeepAwake.apply(previous, previous: nil) }
                }
            }
        } else {
            KeepAwake.apply(mode, previous: previous)
            awakeMode = mode
            defaults.set(mode.rawValue, forKey: "awakeMode")
        }
    }

    // MARK: Lifecycle

    func start() {
        KeepAwake.apply(awakeMode, previous: nil)
        permissionsStartedOver = MacPermissions.healAfterUpdate()
        refreshAddresses()
        startListener(on: deskDefaultPort)
        pathMonitor.pathUpdateHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.refreshAddresses(); self?.registerSoon() }
        }
        pathMonitor.start(queue: DispatchQueue(label: "desk.path"))
        timers.append(Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshPermissions() })
        timers.append(Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in self?.registerSoon() })
        // Rotate an unused pairing code every 10 minutes.
        timers.append(Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in self?.rotateCode() })
    }

    private func startListener(on requested: UInt16) {
        do {
            let params = DeskLink.tcpParameters()
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params, on: NWEndpoint.Port(rawValue: requested) ?? .any)
            l.service = NWListener.Service(name: MacSystem.hostName, type: deskBonjourType, domain: nil,
                                           txtRecord: NWTXTRecord(["id": deskID, "v": String(deskProtocolVersion)]))
            l.stateUpdateHandler = { [weak self, weak l] state in
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.listening = true
                        self.listenerError = nil
                        if let p = l?.port?.rawValue { self.port = p }
                        self.registerSoon()
                    case .failed(let e):
                        self.listening = false
                        if requested != 0, case .posix(let code) = e, code == .EADDRINUSE {
                            self.startListener(on: 0) // port taken: let the system choose
                        } else {
                            self.listenerError = e.localizedDescription
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.startListener(on: requested) }
                        }
                    case .cancelled:
                        self.listening = false
                    default: break
                    }
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                DispatchQueue.main.async { self?.accept(conn) }
            }
            listener?.cancel()
            listener = l
            l.start(queue: DispatchQueue(label: "desk.listener"))
        } catch {
            listenerError = error.localizedDescription
        }
    }

    private func accept(_ connection: NWConnection) {
        let session = HostSession(connection: connection, host: self)
        sessions.append(session)
        session.start()
    }

    func sessionEnded(_ session: HostSession) {
        DispatchQueue.main.async {
            self.sessions.removeAll { $0 === session }
            self.screenStalled = self.sessions.contains(where: { $0.stalled })
            if self.sessions.isEmpty { VirtualDisplayManager.shared.removeAll() }
        }
    }

    func refreshPermissions() {
        let s = ScreenStreamer.hasPermission, a = InputInjector.isTrusted
        if s != screenPermission { screenPermission = s }
        if a != accessibilityPermission { accessibilityPermission = a }
        if let until = pairingLockedUntil, until < Date() { pairingLockedUntil = nil }
    }

    func refreshAddresses() {
        let a = MacSystem.reachableAddresses()
        if a != addresses { addresses = a }
    }

    func rotateCode() {
        lock.lock(); pairCode = PairCode.generate(); lock.unlock()
    }

    // MARK: Trust

    func forget(_ device: TrustedDevice) {
        lock.lock()
        identity.trusted.removeAll { $0.id == device.id }
        identity.save()
        lock.unlock()
        trusted = identity.trusted
        for s in sessions where s.deviceID == device.id { s.disconnect() }
    }

    /// Issues a long-term key to a device that just paired with the code.
    func trust(deviceID: String, name: String) -> Data {
        let key = Handshake.randomBytes(32)
        lock.lock()
        identity.trusted.removeAll { $0.id == deviceID }
        identity.trusted.append(TrustedDevice(id: deviceID, name: name, key: key, pairedAt: Date(), lastSeen: Date()))
        identity.save()
        let list = identity.trusted
        lock.unlock()
        DispatchQueue.main.async { self.trusted = list }
        return key
    }

    // MARK: HostAuthenticator (called on connection queues)

    func authKey(for hello: ClientHello, transcript: Data) -> Result<SymmetricKey, DeskError> {
        lock.lock(); defer { lock.unlock() }
        switch hello.mode {
        case .pair:
            if limiter.isLocked() {
                return .failure(.authFailed("Too many wrong codes. Pairing is paused for 5 minutes on this Mac."))
            }
            return .success(Handshake.pairingKey(code: pairCode, transcript: transcript))
        case .token:
            guard let device = identity.trusted.first(where: { $0.id == hello.deviceID }) else {
                return .failure(.authFailed("This iPhone isn't paired with this Mac anymore. Pair it again with the code."))
            }
            return .success(SymmetricKey(data: device.key))
        }
    }

    func authenticationFailed(for hello: ClientHello) {
        lock.lock()
        var locked = false
        if hello.mode == .pair {
            locked = limiter.recordFailure()
            if locked { pairCode = PairCode.generate() }
        }
        let until = limiter.lockedUntil
        lock.unlock()
        DispatchQueue.main.async {
            if locked { self.pairingLockedUntil = until }
            self.log(device: hello.deviceName, title: "Connection refused", detail: hello.mode == .pair ? "Wrong pairing code" : "Unknown device", ok: false)
        }
    }

    func authenticationSucceeded(for hello: ClientHello) {
        lock.lock()
        if hello.mode == .pair {
            limiter.recordSuccess()
            pairCode = PairCode.generate() // a code works once
        } else if let i = identity.trusted.firstIndex(where: { $0.id == hello.deviceID }) {
            identity.trusted[i].lastSeen = Date()
            identity.trusted[i].name = hello.deviceName
            identity.save()
        }
        let list = identity.trusted
        lock.unlock()
        DispatchQueue.main.async {
            self.trusted = list
            self.log(device: hello.deviceName, title: hello.mode == .pair ? "Paired" : "Connected", detail: "", ok: true)
        }
    }

    // MARK: Activity

    func log(device: String, title: String, detail: String, ok: Bool) {
        let entry = ActivityEntry(device: device, title: title, detail: detail, ok: ok)
        DispatchQueue.main.async {
            self.activity.insert(entry, at: 0)
            if self.activity.count > 100 { self.activity.removeLast(self.activity.count - 100) }
        }
    }

    // MARK: Desk ID registry

    private var registerWork: DispatchWorkItem?

    func registerSoon() {
        registerWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.register() }
        registerWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func register() {
        guard publishDeskID else { registryStatus = "Desk ID lookup is off"; return }
        guard listening else { return }
        let id = identity
        let addrs = addresses, p = port
        Task {
            do {
                try await DeskAPI.shared.register(deskID: id.deskID, secret: id.registrySecret, name: MacSystem.hostName,
                                                  addresses: addrs, port: p, appVersion: MacSystem.appVersion)
                await MainActor.run { self.registryStatus = "Reachable by Desk ID" }
            } catch let e as DeskAPI.APIError where e.code == "desk_id_taken" {
                // Extremely unlikely collision: pick a new ID and try again.
                await MainActor.run {
                    self.lock.lock()
                    self.identity.deskID = DeskID.generate()
                    self.identity.save()
                    self.lock.unlock()
                    self.deskID = self.identity.deskID
                    HostIdentityName.deskID = self.identity.deskID
                    self.registerSoon()
                }
            } catch {
                await MainActor.run { self.registryStatus = "Desk ID lookup unavailable (offline?)" }
            }
        }
    }
}

/// Owns the virtual displays created for phones.
final class VirtualDisplayManager {
    static let shared = VirtualDisplayManager()
    private var displays: [UInt32: DeskVirtualDisplay] = [:]

    func isVirtual(_ id: CGDirectDisplayID) -> Bool { displays[id] != nil }

    /// Creates a HiDPI virtual display of the given pixel size. Must be called on the main thread.
    func create(width: Int, height: Int) -> CGDirectDisplayID? {
        let w = UInt32(min(max(width, 640), 3840)) & ~1
        let h = UInt32(min(max(height, 480), 3840)) & ~1
        guard let d = DeskVirtualDisplay.make(name: "Desk iPhone Display", width: w, height: h, hiDPI: true) else { return nil }
        displays[d.displayID] = d
        return d.displayID
    }

    func remove(_ id: CGDirectDisplayID) { displays[id] = nil }
    func removeAll() { displays.removeAll() }
}
