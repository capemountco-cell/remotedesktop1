import Foundation
import Network
import UIKit
import ImageIO

/// The iPhone side of a live Desk session: connection, screen frames, input, commands.
final class SessionController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case connecting(String)
        case connected
        case failed(String)
        case ended
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var frame: UIImage?
    @Published private(set) var frameSize = CGSize(width: 16, height: 10)
    @Published private(set) var welcome: Welcome?
    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var activeDisplay: UInt32 = 0
    @Published private(set) var apps: [RunningApp] = []
    @Published private(set) var notice: String?
    /// The last message from the Mac while no picture has arrived; stays on the screen area until a frame comes.
    @Published private(set) var screenHint: String?
    @Published private(set) var latencyMs: Int?
    @Published private(set) var fps: Double = 0
    @Published private(set) var kbps: Double = 0
    @Published private(set) var macClipboard: String?
    /// What's in front on the Mac, for voice commands. Refreshed on request.
    @Published private(set) var focus: FocusInfo?
    @Published var mac: SavedMac
    /// Why the last attempt failed, so the failure screen can offer the right help.
    @Published private(set) var failure: Failure = .other
    /// 1…maxRetries while Desk is reconnecting by itself after a dropped connection, else 0.
    @Published private(set) var retryAttempt = 0
    @Published private(set) var waking = false
    let maxRetries = 3
    private var retryWork: DispatchWorkItem?

    enum Failure { case lost, unreachable, notPaired, other }

    private(set) var lastJPEG: Data?
    private var link: DeskLink?
    private let decodeQueue = DispatchQueue(label: "desk.decode", qos: .userInteractive)
    private var meter = RateMeter()
    private var pingTimer: Timer?
    private var appsTimer: Timer?
    private var commandWaiters: [String: CheckedContinuation<(String, Int32), Never>] = [:]
    private var systemInfoWaiters: [CheckedContinuation<String, Never>] = []
    private var focusWaiters: [CheckedContinuation<FocusInfo?, Never>] = []
    private var actionWaiters: [String: CheckedContinuation<(Bool, String), Never>] = [:]
    private let waitLock = NSLock()
    private var userClosed = false

    init(mac: SavedMac) { self.mac = mac }

    var isConnected: Bool { phase == .connected }

    // MARK: Connect

    /// Tries Bonjour first, then each saved address. Pairing code only for first-time pairing.
    func connect(pairingCode: String? = nil, preferred: NWEndpoint? = nil) {
        userClosed = false
        retryWork?.cancel()
        let credential: ClientCredential
        if let code = pairingCode {
            credential = .pairingCode(code)
        } else if let key = MacStore.shared.deviceKey(for: mac) {
            credential = .deviceKey(key)
        } else {
            failure = .notPaired
            retryAttempt = 0
            phase = .failed("This iPhone isn't paired with \(mac.name). Pair it again with the code shown on the Mac.")
            return
        }
        var endpoints: [NWEndpoint] = []
        if let preferred { endpoints.append(preferred) }
        if let nearby = Discovery.shared.nearby(for: mac) { endpoints.append(nearby.endpoint) }
        for a in mac.addresses {
            if let hp = HostAddress.parse(a, defaultPort: mac.port), let port = NWEndpoint.Port(rawValue: hp.port) {
                endpoints.append(.hostPort(host: NWEndpoint.Host(hp.host), port: port))
            }
        }
        guard !endpoints.isEmpty else {
            failure = .unreachable
            retryAttempt = 0
            phase = .failed("No address for \(mac.name). Make sure Desk is open on the Mac and on the same Wi-Fi, or use Tailscale.")
            return
        }
        phase = .connecting("Connecting to \(mac.name)…")
        attempt(endpoints, index: 0, credential: credential, lastError: nil)
    }

    private func attempt(_ endpoints: [NWEndpoint], index: Int, credential: ClientCredential, lastError: Error?) {
        guard index < endpoints.count else {
            let reason = (lastError as? LocalizedError)?.errorDescription ?? lastError?.localizedDescription
            if retryAttempt > 0 && retryAttempt < maxRetries {
                retryAttempt += 1
                failure = .lost
                phase = .failed("Connection to \(mac.name) was lost.")
                scheduleRetry()
                return
            }
            retryAttempt = 0
            waking = false
            failure = .unreachable
            phase = .failed(reason.map { "Couldn't reach \(mac.name). \($0)" } ??
                            "Couldn't reach \(mac.name). Check that Desk is open on the Mac and both are online.")
            return
        }
        let conn = NWConnection(to: endpoints[index], using: DeskLink.tcpParameters())
        let link = DeskLink(connection: conn, queue: DispatchQueue(label: "desk.client.link", qos: .userInteractive))
        self.link = link
        link.onSecure = { [weak self] _, _ in
            DispatchQueue.main.async { self?.phase = .connecting("Securing connection…") }
        }
        link.onEnvelope = { [weak self] env in self?.receive(env) }
        link.onClose = { [weak self, weak link] error in
            DispatchQueue.main.async {
                guard let self, self.link === link else { return }
                let wasConnected = self.phase == .connected
                if case DeskError.authFailed(let reason)? = error as? DeskError {
                    self.failure = .other
                    self.retryAttempt = 0
                    self.phase = .failed(reason)
                } else if wasConnected || self.welcome != nil {
                    self.stopTimers()
                    self.failAllWaiters()
                    if self.userClosed {
                        self.phase = .ended
                    } else {
                        // Wi-Fi blips and a Mac that dozes for a moment are common: try again by ourselves first.
                        self.failure = .lost
                        self.retryAttempt = 1
                        self.phase = .failed("Connection to \(self.mac.name) was lost.")
                        self.scheduleRetry()
                    }
                } else if !self.userClosed {
                    self.attempt(endpoints, index: index + 1, credential: credential, lastError: error)
                }
            }
        }
        link.startClient(deviceID: DeviceIdentity.id, deviceName: DeviceIdentity.name, credential: credential)
    }

    /// The person asked to try again: a fresh round, not part of the automatic retries.
    func retryNow() {
        retryAttempt = 0
        waking = false
        connect()
    }

    /// Sends Wake on LAN, then gives the Mac a few seconds and reconnects with automatic retries.
    func wakeAndConnect() {
        retryWork?.cancel()
        _ = Self.wake(mac)
        waking = true
        failure = .lost
        retryAttempt = 1
        scheduleRetry(after: 4)
    }

    private func scheduleRetry(after delay: TimeInterval? = nil) {
        retryWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.userClosed, case .failed = self.phase else { return }
            self.connect()
        }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (delay ?? 1.5 * Double(retryAttempt)), execute: work)
    }

    func disconnect() {
        retryWork?.cancel()
        retryAttempt = 0
        if let jpeg = lastJPEG { MacSnapshot.save(jpeg, for: mac.id) }
        userClosed = true
        link?.close()
        stopTimers()
        failAllWaiters()
        phase = .ended
    }

    // MARK: Receive

    private func receive(_ env: Envelope) {
        switch env {
        case .frame(let f):
            decodeQueue.async { [weak self] in
                guard let self else { return }
                let image = Self.decode(f.jpeg)
                self.link?.send(.frameAck(seq: f.seq))
                let now = ProcessInfo.processInfo.systemUptime
                self.meter.add(bytes: f.jpeg.count, at: now)
                let fps = self.meter.fps(now: now), kbps = self.meter.kilobitsPerSecond(now: now)
                DispatchQueue.main.async {
                    self.lastJPEG = f.jpeg
                    if let image { self.frame = image; self.screenHint = nil }
                    let size = CGSize(width: Int(f.width), height: Int(f.height))
                    if size != self.frameSize { self.frameSize = size }
                    self.fps = fps
                    self.kbps = kbps
                }
            }
        case .control(let m):
            DispatchQueue.main.async { self.handle(m) }
        }
    }

    private static func decode(_ data: Data) -> UIImage? {
        let opts = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let src = CGImageSourceCreateWithData(data as CFData, opts),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: cg)
    }

    private func handle(_ m: ControlMessage) {
        switch m {
        case .welcome(let w):
            welcome = w
            displays = w.displays
            activeDisplay = w.activeDisplayID
            if let key = w.deviceKey { MacStore.shared.setDeviceKey(key, for: mac.id) }
            updateSavedMac(from: w)
            phase = .connected
            retryAttempt = 0
            waking = false
            startTimers()
            applyQualityPreset()
            if UserDefaults.standard.bool(forKey: Prefs.phoneDisplay) { setPhoneDisplay(true) }
        case .displays(let list, let active):
            displays = list
            activeDisplay = active
        case .apps(let a): apps = a
        case .systemInfo(let s):
            waitLock.lock(); let waiters = systemInfoWaiters; systemInfoWaiters = []; waitLock.unlock()
            waiters.forEach { $0.resume(returning: s) }
        case .commandOutput(let id, let output, let code, _):
            resumeCommand(id, output: output, code: code)
        case .commandRejected(let id, let reason):
            resumeCommand(id, output: reason, code: -2)
        case .clipboard(let text):
            macClipboard = text
            UIPasteboard.general.string = text
            show("Copied the Mac's clipboard to your iPhone")
        case .notice(let text):
            if frame == nil { screenHint = text }
            show(text)
        case .focus(let f):
            focus = f
            waitLock.lock(); let w = focusWaiters; focusWaiters = []; waitLock.unlock()
            w.forEach { $0.resume(returning: f) }
        case .actionDone(let id, let ok, let detail):
            resumeAction(id, ok: ok, detail: detail)
        case .pong(let t):
            latencyMs = Int((ProcessInfo.processInfo.systemUptime - t) * 1000)
        default: break
        }
    }

    private func updateSavedMac(from w: Welcome) {
        var m = mac
        if m.name == "Mac" || m.name.isEmpty { m.name = w.hostName }
        m.deskID = w.deskID
        m.model = w.macModel
        m.osVersion = w.osVersion
        m.appVersion = w.appVersion
        m.macAddress = w.macAddress ?? m.macAddress
        m.lastConnected = Date()
        if case let .hostPort(host, _)? = link?.connection.currentPath?.remoteEndpoint {
            let h = "\(host)".split(separator: "%").first.map(String.init) ?? "\(host)"
            if !m.addresses.contains(h) { m.addresses.insert(h, at: 0) }
        }
        m.addresses = Array(m.addresses.prefix(6))
        mac = m
        MacStore.shared.upsert(m)
    }

    func show(_ text: String) {
        notice = text
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.notice == current { self?.notice = nil }
        }
    }

    private func startTimers() {
        stopTimers()
        pingTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.send(.ping(t: ProcessInfo.processInfo.systemUptime))
        }
        appsTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.send(.appsRequest)
        }
        restartTextFieldWatch()
    }

    private func stopTimers() {
        textFieldTimer?.invalidate(); textFieldTimer = nil
        pingTimer?.invalidate(); pingTimer = nil
        appsTimer?.invalidate(); appsTimer = nil
    }

    // MARK: Send

    func send(_ m: ControlMessage) {
        link?.send(m)
        if watchTyping { noteTyping(m) }
        if watchTextField { noteClick(m) }
    }

    // MARK: Text field watch (the trackpad's Enter button)

    /// True while the trackpad is showing: the Mac is asked about once a second, and right after each click,
    /// whether a text field is active, so the Enter button can show only then.
    var watchTextField = false {
        didSet { if watchTextField != oldValue { restartTextFieldWatch() } }
    }
    private var textFieldTimer: Timer?

    private func restartTextFieldWatch() {
        textFieldTimer?.invalidate(); textFieldTimer = nil
        guard watchTextField, isConnected else { return }
        link?.send(.focusRequest)
        let t = Timer(timeInterval: 1.2, repeats: true) { [weak self] _ in
            guard let self, self.isConnected else { return }
            self.link?.send(.focusRequest)
        }
        RunLoop.main.add(t, forMode: .common)
        textFieldTimer = t
    }

    private func noteClick(_ m: ControlMessage) {
        switch m {
        case .click, .mouseButton(_, false): break
        default: return
        }
        // The app takes a moment to move focus to what was clicked.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.watchTextField else { return }
            self.link?.send(.focusRequest)
        }
    }

    // MARK: Typing zoom

    /// True while the Mac keyboard is open and "Zoom in while typing" is on: each key asks the Mac where the
    /// focused text field and cursor are, and the screen zooms to them.
    var watchTyping = false {
        didSet { if !watchTyping { typingWork?.cancel(); typingWork = nil } }
    }
    private var typingWork: DispatchWorkItem?
    private var lastTypingAsk: TimeInterval = 0

    private func noteTyping(_ m: ControlMessage) {
        switch m {
        case .key(_, true, _), .keyTap, .typeText: break
        default: return
        }
        // Ask shortly after typing pauses (the app has drawn the new cursor by then), and at least twice a second
        // during a long burst so the view keeps up.
        typingWork?.cancel()
        let now = ProcessInfo.processInfo.systemUptime
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.watchTyping else { return }
            self.lastTypingAsk = ProcessInfo.processInfo.systemUptime
            self.link?.send(.focusRequest)
        }
        typingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (now - lastTypingAsk > 0.5 ? 0.08 : 0.18), execute: work)
    }

    func keyTap(_ code: UInt16, _ mods: KeyModifiers = []) { send(.keyTap(code: code, modifiers: mods)) }

    func applyQualityPreset() {
        let i = UserDefaults.standard.integer(forKey: Prefs.qualityPreset)
        let preset = StreamSettings.presets[min(max(i, 0), StreamSettings.presets.count - 1)].settings
        send(.setStreamSettings(preset))
    }

    /// Orientation the iPhone-sized display is shaped for. Rotating the phone reshapes it (like Screens' auto-resize).
    private(set) var phoneDisplayLandscape = true
    /// Points the Mac screen gets in the portrait session screen; the iPhone-sized display is made exactly this shape.
    var portraitScreenArea: CGSize = .zero
    private var resizeWork: DispatchWorkItem?

    func setPhoneDisplay(_ on: Bool) {
        let size = PhoneDisplayMath.size(nativePortrait: UIScreen.main.nativeBounds.size, landscape: phoneDisplayLandscape,
                                         portraitArea: portraitScreenArea, scale: UIScreen.main.scale)
        send(.virtualDisplay(enabled: on, width: size.width, height: size.height))
    }

    /// Called by the session screen when the phone rotates. Debounced so a quick wiggle doesn't rebuild the display.
    func orientationChanged(landscape: Bool, initial: Bool = false) {
        guard landscape != phoneDisplayLandscape else { return }
        phoneDisplayLandscape = landscape
        guard !initial, isConnected, UserDefaults.standard.bool(forKey: Prefs.phoneDisplay) else { return }
        resizeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.setPhoneDisplay(true)
            self?.show(landscape ? "Mac display reshaped for landscape" : "Mac display reshaped for portrait")
        }
        resizeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func sendClipboard() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { show("Your iPhone clipboard is empty"); return }
        send(.clipboardSet(text))
        show("Sent your clipboard to the Mac")
    }

    // MARK: Commands (Geek Squad)

    func runCommand(_ command: String, admin: Bool) async -> (output: String, exitCode: Int32) {
        guard isConnected else { return ("Not connected to the Mac.", -3) }
        let id = UUID().uuidString
        return await withCheckedContinuation { (c: CheckedContinuation<(String, Int32), Never>) in
            waitLock.lock(); commandWaiters[id] = c; waitLock.unlock()
            send(.runCommand(id: id, command: command, admin: admin))
            DispatchQueue.main.asyncAfter(deadline: .now() + 180) { [weak self] in
                self?.resumeCommand(id, output: "No answer from the Mac after 3 minutes.", code: 124)
            }
        }
    }

    private func resumeCommand(_ id: String, output: String, code: Int32) {
        waitLock.lock(); let c = commandWaiters.removeValue(forKey: id); waitLock.unlock()
        c?.resume(returning: (output, code))
    }

    func systemInfo() async -> String {
        guard isConnected else { return "" }
        return await withCheckedContinuation { (c: CheckedContinuation<String, Never>) in
            waitLock.lock(); systemInfoWaiters.append(c); waitLock.unlock()
            send(.systemInfoRequest)
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
                guard let self else { return }
                self.waitLock.lock(); let w = self.systemInfoWaiters; self.systemInfoWaiters = []; self.waitLock.unlock()
                w.forEach { $0.resume(returning: "") }
            }
        }
    }

    // MARK: Voice commands

    /// Asks the Mac what's in front. Gives up after a second and a half (returns the last known state).
    func refreshFocus() async -> FocusInfo? {
        guard isConnected else { return nil }
        return await withCheckedContinuation { (c: CheckedContinuation<FocusInfo?, Never>) in
            waitLock.lock(); focusWaiters.append(c); waitLock.unlock()
            send(.focusRequest)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self else { return }
                self.waitLock.lock(); let w = self.focusWaiters; self.focusWaiters = []; self.waitLock.unlock()
                w.forEach { $0.resume(returning: self.focus) }
            }
        }
    }

    /// Opens or quits an app, or opens a link, on the Mac.
    func perform(_ action: MacAction) async -> (ok: Bool, detail: String) {
        guard isConnected else { return (false, "Not connected to the Mac.") }
        let id = UUID().uuidString
        return await withCheckedContinuation { (c: CheckedContinuation<(Bool, String), Never>) in
            waitLock.lock(); actionWaiters[id] = c; waitLock.unlock()
            send(.perform(id: id, action: action))
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.resumeAction(id, ok: false, detail: "The Mac didn't answer.")
            }
        }
    }

    private func resumeAction(_ id: String, ok: Bool, detail: String) {
        waitLock.lock(); let c = actionWaiters.removeValue(forKey: id); waitLock.unlock()
        c?.resume(returning: (ok, detail))
    }

    private func failAllWaiters() {
        waitLock.lock()
        let cmds = commandWaiters; commandWaiters = [:]
        let infos = systemInfoWaiters; systemInfoWaiters = []
        let focuses = focusWaiters; focusWaiters = []
        let actions = actionWaiters; actionWaiters = [:]
        waitLock.unlock()
        cmds.values.forEach { $0.resume(returning: ("The connection to the Mac closed.", -3)) }
        infos.forEach { $0.resume(returning: "") }
        focuses.forEach { $0.resume(returning: nil) }
        actions.values.forEach { $0.resume(returning: (false, "The connection to the Mac closed.")) }
    }

    // MARK: Wake on LAN

    /// Sends a magic packet to the Mac's last known address and the local broadcast address.
    static func wake(_ mac: SavedMac) -> String {
        guard let hw = mac.macAddress, let packet = WakeOnLAN.magicPacket(mac: hw) else {
            return "Connect once first so Desk learns this Mac's network address."
        }
        var targets = ["255.255.255.255"]
        targets.append(contentsOf: mac.addresses.filter { $0.split(separator: ".").count == 4 })
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return "Couldn't open a network socket." }
        defer { close(fd) }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        var sent = 0
        for t in targets {
            var addr = sockaddr_in()
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(9).bigEndian
            inet_pton(AF_INET, t, &addr.sin_addr)
            let r = packet.withUnsafeBytes { buf in
                withUnsafePointer(to: &addr) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, buf.baseAddress, packet.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
            if r > 0 { sent += 1 }
        }
        return sent > 0 ? "Wake signal sent to \(mac.name). Give it a few seconds, then connect."
                        : "Couldn't send the wake signal on this network."
    }
}
