import AppKit
import Network

/// One connected iPhone: streams the screen to it and applies its input.
final class HostSession: ObservableObject, Identifiable {
    let id = UUID()
    let link: DeskLink
    private weak var host: HostController?
    private let streamer = ScreenStreamer()
    private let injector = InputInjector()
    private let work = DispatchQueue(label: "desk.session.work", qos: .userInitiated)
    private var settings = StreamSettings()
    private var virtualDisplayID: CGDirectDisplayID?
    private var appOrder: [String] = []
    private var appsSignature = ""
    private var appWatchers: [NSObjectProtocol] = []
    private var appPoll: Timer?

    @Published private(set) var deviceName = "iPhone"
    @Published private(set) var deviceID = ""
    @Published private(set) var connectedAt: Date?
    /// The Mac apps the phone's app row shows right now (the front one is marked active).
    @Published private(set) var sharedApps: [RunningApp] = []
    @Published private(set) var framesSent = 0
    /// Connected, but no frame has gone out for a while.
    @Published private(set) var stalled = false

    init(connection: NWConnection, host: HostController) {
        self.link = DeskLink(connection: connection, queue: DispatchQueue(label: "desk.session.link", qos: .userInteractive))
        self.host = host
    }

    func start() {
        guard let host else { return }
        link.onSecure = { [weak self] _, hello in
            guard let self, let hello else { return }
            DispatchQueue.main.async { self.didAuthenticate(hello) }
        }
        link.onEnvelope = { [weak self] env in
            guard case .control(let m) = env else { return }
            self?.handle(m)
        }
        link.onClose = { [weak self] _ in
            guard let self else { return }
            // A drag in progress when the phone went away would leave the Mac's button held down.
            self.link.queue.async { self.injector.releaseAll() }
            Task { @MainActor in AutopilotOverlay.shared.hide() }
            Task { await self.streamer.stop() }
            DispatchQueue.main.async {
                self.stopWatchingApps()
                if let v = self.virtualDisplayID { VirtualDisplayManager.shared.remove(v) }
                if self.connectedAt != nil { self.host?.log(device: self.deviceName, title: "Disconnected", detail: "", ok: true) }
                self.host?.sessionEnded(self)
            }
        }
        link.startHost(authenticator: host)
    }

    func disconnect() { link.close() }

    private func didAuthenticate(_ hello: ClientHello) {
        guard let host else { return }
        deviceName = hello.deviceName
        deviceID = hello.deviceID
        connectedAt = Date()
        let key: Data? = hello.mode == .pair ? host.trust(deviceID: hello.deviceID, name: hello.deviceName) : nil
        if !ScreenStreamer.hasPermission { ScreenStreamer.requestPermission() }
        if !InputInjector.isTrusted { InputInjector.requestTrust() }

        streamer.onFrame = { [weak self] frame in
            guard let self else { return }
            self.link.send(.frame(frame))
            DispatchQueue.main.async {
                self.framesSent += 1
                if self.stalled { self.stalled = false; self.host?.screenStalled = self.host?.sessions.contains(where: { $0.stalled }) ?? false }
            }
        }
        streamer.onStop = { [weak self] error in
            self?.link.send(.notice("Screen sharing stopped: \(error?.localizedDescription ?? "unknown reason")"))
        }

        Task {
            let displays = await ScreenStreamer.displays()
            let active = displays.first(where: { $0.id == CGMainDisplayID() })?.id ?? displays.first?.id ?? CGMainDisplayID()
            let welcome = Welcome(hostName: MacSystem.hostName, deskID: host.deskID, macModel: MacSystem.model,
                                  osVersion: MacSystem.osVersion, appVersion: MacSystem.appVersion, deviceKey: key,
                                  displays: displays, activeDisplayID: active, macAddress: MacSystem.primaryMACAddress(),
                                  aiCommandsAllowed: host.allowAICommands, streamSettings: settings,
                                  features: ["autopilot"])
            link.send(.welcome(welcome))
            await MainActor.run { self.startWatchingApps() }
            if !ScreenStreamer.hasPermission {
                link.send(.notice("Allow Screen Recording for Desk on the Mac (System Settings › Privacy & Security), then reconnect."))
            }
            if !InputInjector.isTrusted {
                link.send(.notice("Allow Accessibility for Desk on the Mac so your taps and keys reach it."))
            }
            await startStream(display: active)
            await watchForPicture()
        }
    }

    /// If no frame goes out, try once more, then tell both screens what to do instead of showing black.
    private func watchForPicture() async {
        try? await Task.sleep(for: .seconds(4))
        if await MainActor.run(body: { framesSent }) > 0 { return }
        if ScreenStreamer.hasPermission {
            await streamer.stop()
            streamer.resetFlow()
            await startStream(display: streamer.displayID)
            try? await Task.sleep(for: .seconds(4))
            if await MainActor.run(body: { framesSent }) > 0 { return }
        }
        let alive = await MainActor.run { () -> Bool in
            guard let host, host.sessions.contains(where: { $0 === self }) else { return false }
            stalled = true
            host.screenStalled = true
            return true
        }
        if alive { link.send(.notice(Self.noPictureHelp)) }
    }

    static let noPictureHelp = "Your Mac isn't sharing its screen yet. On the Mac, click the Desk icon in the menu bar, then Fix Screen Recording."

    private func startStream(display: CGDirectDisplayID) async {
        do {
            try await streamer.start(displayID: display, settings: settings)
            injector.displayID = streamer.displayID
        } catch {
            link.send(.notice("Can't capture the screen: \(error.localizedDescription)"))
        }
    }

    private func sendDisplays() {
        Task {
            let displays = await ScreenStreamer.displays()
            link.send(.displays(displays, active: streamer.displayID))
        }
    }

    /// Keeps the iPhone's dock in step with the Mac: an app shows up the moment it opens or comes to the front,
    /// and leaves when its last window closes. Only changes are sent.
    private func startWatchingApps() {
        stopWatchingApps()
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
                                          NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                                          NSWorkspace.didUnhideApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification]
        appWatchers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.sendApps()
                // A new app's first window can appear a moment after it launches.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.sendApps() }
            }
        }
        // Windows opening and closing inside an app don't post a notification, so look again often (cheap).
        appPoll = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.sendApps() }
        sendApps(force: true)
    }

    private func stopWatchingApps() {
        appWatchers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        appWatchers = []
        appPoll?.invalidate(); appPoll = nil
    }

    private func sendApps(force: Bool = false) {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.sendApps(force: force) }; return }
        let apps = MacSystem.activeApps()
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        appOrder = AppDockOrder.merge(previous: appOrder, current: apps.compactMap(\.bundleIdentifier))
        let signature = appOrder.joined(separator: ",") + "|" + (front ?? "")
        guard force || signature != appsSignature else { return }
        appsSignature = signature
        var byID: [String: NSRunningApplication] = [:]
        for app in apps { if let id = app.bundleIdentifier, byID[id] == nil { byID[id] = app } }
        let list = appOrder.compactMap { byID[$0] }.map { MacSystem.runningApp($0, frontmost: front) }
        sharedApps = list
        link.send(.apps(list))
    }

    // MARK: Messages (on the link queue — keep input handling inline for low latency)

    private func handle(_ m: ControlMessage) {
        switch m {
        case .frameAck: streamer.acknowledge()
        case .mouseMove(let dx, let dy): injector.moveBy(dx: dx, dy: dy)
        case .mouseMoveTo(let x, let y): injector.moveTo(x: x, y: y)
        case .mouseButton(let b, let down): injector.button(b, down: down)
        case .click(let b, let count): injector.click(b, count: count)
        case .scroll(let dx, let dy): injector.scroll(dx: dx, dy: dy)
        case .key(let code, let down, let mods): injector.key(code, down: down, modifiers: mods)
        case .keyTap(let code, let mods): injector.tap(code, modifiers: mods)
        case .media(let k): DispatchQueue.main.async { self.injector.media(k) }
        case .typeText(let t): injector.type(t)
        case .autopilot(let state, let text):
            let display = injector.displayID
            Task { @MainActor in
                AutopilotOverlay.shared.show(state: state, text: text, device: self.deviceName, display: display) { [weak self] in
                    self?.link.send(.autopilotStop)
                }
            }
        case .setStreamSettings(let s):
            settings = s.clamped
            streamer.update(settings: settings)
        case .selectDisplay(let id):
            Task {
                try? await streamer.switchDisplay(id)
                injector.displayID = streamer.displayID
                sendDisplays()
            }
        case .virtualDisplay(let enabled, let w, let h):
            DispatchQueue.main.async { self.setVirtualDisplay(enabled: enabled, width: w, height: h) }
        case .power(let action):
            host?.log(device: deviceName, title: "Power: \(action.rawValue)", detail: "", ok: true)
            DispatchQueue.main.async { MacSystem.perform(action) }
        case .launchApp(let bundleID):
            DispatchQueue.main.async {
                MacSystem.activate(bundleID: bundleID) { ok in
                    if !ok { self.link.send(.notice("That app didn't come to the front. Try tapping it again.")) }
                    self.sendApps()
                }
            }
        case .appsRequest: sendApps(force: true)
        case .systemInfoRequest:
            work.async { [weak self] in self?.link.send(.systemInfo(MacSystem.systemSnapshot())) }
        case .runCommand(let id, let command, let admin): run(id: id, command: command, admin: admin)
        case .clipboardSet(let text):
            DispatchQueue.main.async { MacSystem.clipboardText = text }
        case .clipboardRequest:
            DispatchQueue.main.async { self.link.send(.clipboard(MacSystem.clipboardText)) }
        case .ping(let t): link.send(.pong(t: t))
        case .focusRequest:
            DispatchQueue.main.async { self.link.send(.focus(MacFocus.info())) }
        case .perform(let id, let action):
            DispatchQueue.main.async {
                MacFocus.perform(action) { ok, detail in
                    self.host?.log(device: self.deviceName, title: "Voice: \(action.label)", detail: detail, ok: ok)
                    self.link.send(.actionDone(id: id, ok: ok, detail: detail))
                    self.sendApps()
                }
            }
        default: break
        }
    }

    private func setVirtualDisplay(enabled: Bool, width: Int, height: Int) {
        if enabled {
            if let old = virtualDisplayID { VirtualDisplayManager.shared.remove(old) }
            guard let id = VirtualDisplayManager.shared.create(width: width, height: height) else {
                link.send(.notice("This Mac couldn't add a virtual display."))
                return
            }
            virtualDisplayID = id
            // Give WindowServer a moment to bring the display online before capturing it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                Task {
                    try? await self.streamer.switchDisplay(id)
                    self.injector.displayID = self.streamer.displayID
                    self.sendDisplays()
                    // A new display starts empty: bring the window you were using onto it, sized to fill it.
                    await MainActor.run { MacSystem.moveFrontWindow(to: id) }
                }
            }
        } else if let id = virtualDisplayID {
            virtualDisplayID = nil
            Task {
                try? await streamer.switchDisplay(CGMainDisplayID())
                injector.displayID = streamer.displayID
                await MainActor.run { VirtualDisplayManager.shared.remove(id) }
                sendDisplays()
            }
        }
    }

    private func run(id: String, command: String, admin: Bool) {
        guard let host else { return }
        guard host.allowAICommands else {
            link.send(.commandRejected(id: id, reason: "Running commands is turned off in Desk on the Mac."))
            return
        }
        let (cmd, hadSudo) = CommandSafety.stripSudo(command)
        if case .blocked(let reason) = CommandSafety.check(cmd) {
            host.log(device: deviceName, title: "Blocked command", detail: cmd, ok: false)
            link.send(.commandRejected(id: id, reason: "Blocked by Desk for safety: \(reason)."))
            return
        }
        let name = deviceName
        work.async { [weak self] in
            let result = MacSystem.run(CommandSafety.launchArguments(command: cmd, admin: admin || hadSudo))
            host.log(device: name, title: "Ran command (exit \(result.exitCode))", detail: cmd, ok: result.exitCode == 0)
            self?.link.send(.commandOutput(id: id, output: CommandSafety.truncate(result.output),
                                           exitCode: result.exitCode, durationMs: result.durationMs))
        }
    }
}
