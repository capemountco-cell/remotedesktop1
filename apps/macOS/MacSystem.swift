import AppKit
import Foundation
import IOKit.pwr_mgt
import IOKit.ps

/// Everything Desk needs from macOS that isn't screen capture or input.
enum MacSystem {
    // MARK: Identity

    static var hostName: String { Host.current().localizedName ?? ProcessInfo.processInfo.hostName }

    /// "MacBook (Mac16,12)" on a Mac with a built-in battery, else the identifier, so the iPhone can
    /// show a laptop or desktop icon (Apple silicon identifiers don't say which).
    static var model: String {
        let id = sysctlString("hw.model") ?? "Mac"
        if id.lowercased().hasPrefix("macbook") || !hasInternalBattery { return id }
        return "MacBook (\(id))"
    }

    static var hasInternalBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return list.contains { ps in
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] else { return false }
            return d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
        }
    }

    static var osVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    // MARK: Network

    /// IPv4 addresses an iPhone can reach: Wi-Fi/Ethernet and Tailscale (100.64.0.0/10).
    static func reachableAddresses() -> [String] {
        var result: [(String, String)] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            let flags = Int32(p.pointee.ifa_flags)
            if let sa = p.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET),
               flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let addr = String(cString: host)
                    let name = String(cString: p.pointee.ifa_name)
                    if !addr.hasPrefix("169.254.") { result.append((name, addr)) }
                }
            }
            ptr = p.pointee.ifa_next
        }
        // LAN interfaces first, then Tailscale/VPN.
        let sorted = result.sorted { a, b in
            let ra = a.0.hasPrefix("en") ? 0 : 1, rb = b.0.hasPrefix("en") ? 0 : 1
            return ra == rb ? a.0 < b.0 : ra < rb
        }
        var seen = Set<String>()
        return sorted.map(\.1).filter { seen.insert($0).inserted }
    }

    /// Hardware address of en0, for Wake-on-LAN.
    static func primaryMACAddress() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let p = ptr {
            if let sa = p.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_LINK),
               String(cString: p.pointee.ifa_name) == "en0" {
                let mac: String? = sa.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { dl in
                    let len = Int(dl.pointee.sdl_alen)
                    guard len == 6 else { return nil }
                    let offset = Int(dl.pointee.sdl_nlen)
                    return withUnsafePointer(to: &dl.pointee.sdl_data) { dataPtr in
                        dataPtr.withMemoryRebound(to: UInt8.self, capacity: offset + len) { bytes in
                            (0..<len).map { String(format: "%02x", bytes[offset + $0]) }.joined(separator: ":")
                        }
                    }
                }
                if let mac { return mac }
            }
            ptr = p.pointee.ifa_next
        }
        return nil
    }

    // MARK: Shell

    struct ShellResult { var output: String; var exitCode: Int32; var durationMs: Int }

    /// Runs a process, capturing stdout+stderr, killing it after `timeout`.
    static func run(_ argv: [String], timeout: TimeInterval = 120) -> ShellResult {
        let start = Date()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: argv[0])
        process.arguments = Array(argv.dropFirst())
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["TERM"] = "dumb"
        process.environment = env
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        var data = Data()
        let lock = NSLock()
        pipe.fileHandleForReading.readabilityHandler = { h in
            let chunk = h.availableData
            lock.lock()
            if data.count < 2_000_000 { data.append(chunk) }
            lock.unlock()
        }
        do { try process.run() } catch {
            return ShellResult(output: "Could not start: \(error.localizedDescription)", exitCode: -1, durationMs: 0)
        }
        let deadline = Date().addingTimeInterval(timeout)
        var timedOut = false
        while process.isRunning {
            if Date() > deadline { process.terminate(); timedOut = true; break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        process.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        let rest = pipe.fileHandleForReading.readDataToEndOfFile()
        lock.lock(); data.append(rest); lock.unlock()
        var out = String(decoding: data, as: UTF8.self)
        if timedOut { out += "\n[Stopped after \(Int(timeout)) seconds]" }
        return ShellResult(output: out, exitCode: timedOut ? 124 : process.terminationStatus,
                           durationMs: Int(Date().timeIntervalSince(start) * 1000))
    }

    static func shell(_ command: String, timeout: TimeInterval = 15) -> String {
        run(["/bin/zsh", "-c", command], timeout: timeout).output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Snapshot the Geek Squad assistant gets with every request.
    static func systemSnapshot() -> String {
        let sections: [(String, String)] = [
            ("Mac", "\(hostName) — \(model)"),
            ("OS", shell("sw_vers | tr '\\n' ' '")),
            ("Chip", sysctlString("machdep.cpu.brand_string") ?? ""),
            ("Memory", "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB"),
            ("Uptime", shell("uptime")),
            ("Disk", shell("df -h / | tail -1")),
            ("Battery", shell("pmset -g batt | tail -n +2 | head -2")),
            ("Wi-Fi", shell("networksetup -getairportnetwork en0 2>/dev/null; ipconfig getifaddr en0")),
            // Desk itself is left out so Emma doesn't mistake the remote session for the user's problem.
            ("Top CPU", shell("ps -Aceo pid,pcpu,pmem,comm -r | grep -v -w Desk | head -6")),
            ("Memory pressure", shell("memory_pressure -Q 2>/dev/null | tail -1")),
        ]
        return sections.filter { !$0.1.isEmpty }.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
    }

    // MARK: Power

    static func perform(_ action: PowerAction) {
        switch action {
        case .sleep:
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) { _ = run(["/usr/bin/pmset", "sleepnow"]) }
        case .displayOff:
            _ = run(["/usr/bin/pmset", "displaysleepnow"])
        case .wakeDisplay:
            DispatchQueue.global().async { _ = run(["/usr/bin/caffeinate", "-u", "-t", "3"]) }
        case .lock:
            InputInjector.lockScreen()
        }
    }

    // MARK: Apps & clipboard

    /// Apps the person is actually using: the one in front, then apps with a window open
    /// (front to back on this Space, then other Spaces, hidden or minimised). Background apps with no window are left out.
    static func activeApps() -> [NSRunningApplication] {
        let me = ProcessInfo.processInfo.processIdentifier
        var pids: [pid_t] = []
        func add(_ pid: pid_t) { if pid != me && !pids.contains(pid) { pids.append(pid) } }
        if let front = NSWorkspace.shared.frontmostApplication { add(front.processIdentifier) }
        func windows(_ options: CGWindowListOption) -> [[String: Any]] {
            CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        }
        for w in windows([.optionOnScreenOnly, .excludeDesktopElements]) where isAppWindow(w, needsTitle: false) {
            if let pid = w[kCGWindowOwnerPID as String] as? pid_t { add(pid) }
        }
        for w in windows([.optionAll, .excludeDesktopElements]) where isAppWindow(w, needsTitle: true) {
            if let pid = w[kCGWindowOwnerPID as String] as? pid_t { add(pid) }
        }
        var byPID: [pid_t: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.bundleIdentifier != nil {
            byPID[app.processIdentifier] = app
        }
        return pids.compactMap { byPID[$0] }
    }

    /// A normal document or app window, not a menu, panel, tooltip or invisible helper.
    private static func isAppWindow(_ w: [String: Any], needsTitle: Bool) -> Bool {
        guard (w[kCGWindowLayer as String] as? Int) == 0,
              (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
              let b = w[kCGWindowBounds as String] as? [String: Any],
              (b["Width"] as? Double ?? 0) >= 80, (b["Height"] as? Double ?? 0) >= 60 else { return false }
        if needsTitle { return !((w[kCGWindowName as String] as? String) ?? "").isEmpty }
        return true
    }

    /// Moves the front app's focused window onto a display and sizes it to fill it (needs Accessibility).
    static func moveFrontWindow(to display: CGDirectDisplayID) {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let window = value else { return }
        let win = window as! AXUIElement
        // Leave room for the menu bar at the top of the display.
        let bounds = CGDisplayBounds(display)
        let top: CGFloat = 25
        var origin = CGPoint(x: bounds.minX, y: bounds.minY + top)
        var size = CGSize(width: bounds.width, height: bounds.height - top)
        if let p = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, p) }
        if let s = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, s) }
        // Position again once resized, in case the move was clamped while the window was still large.
        if let p = AXValueCreate(.cgPoint, &origin) { AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, p) }
    }

    private static var iconCache: [String: Data] = [:]

    static func runningApp(_ app: NSRunningApplication, frontmost: String?) -> RunningApp {
        let id = app.bundleIdentifier ?? ""
        if iconCache[id] == nil, let icon = app.icon, let png = pngData(icon, size: 64) { iconCache[id] = png }
        return RunningApp(name: app.localizedName ?? "App", bundleID: id, iconPNG: iconCache[id], isActive: id == frontmost)
    }

    /// Brings an app to the front the way clicking its Dock icon does.
    /// Desk runs in the background, and since macOS 14 a background app's `activate()` is ignored,
    /// so this goes through Launch Services (which also reopens a window if the app has none),
    /// then checks and falls back to `open -b`.
    static func activate(bundleID: String, completion: ((Bool) -> Void)? = nil) {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        running?.unhide()
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            running?.activate(options: [.activateAllWindows])
            verify(bundleID, completion: completion)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { verify(bundleID, completion: completion) }
        }
    }

    private static func verify(_ bundleID: String, completion: ((Bool) -> Void)?, retried: Bool = false) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID { completion?(true); return }
            guard !retried else { completion?(false); return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-b", bundleID]
            try? p.run()
            verify(bundleID, completion: completion, retried: true)
        }
    }

    static func pngData(_ image: NSImage, size: CGFloat) -> Data? {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    static var clipboardText: String {
        get { NSPasteboard.general.string(forType: .string) ?? "" }
        set {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(newValue, forType: .string)
        }
    }
}
