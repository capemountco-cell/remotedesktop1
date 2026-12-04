import AppKit
import Foundation
import IOKit.pwr_mgt

/// Everything Desk needs from macOS that isn't screen capture or input.
enum MacSystem {
    // MARK: Identity

    static var hostName: String { Host.current().localizedName ?? ProcessInfo.processInfo.hostName }

    static var model: String { sysctlString("hw.model") ?? "Mac" }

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
            ("Top CPU", shell("ps -Aceo pid,pcpu,pmem,comm -r | head -6")),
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

    private static var awakeAssertion: IOPMAssertionID = 0

    /// Keeps the Mac from idle-sleeping while Desk is running (it can still sleep on request).
    static func setKeepAwake(_ on: Bool) {
        if on, awakeAssertion == 0 {
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "Desk keeps your Mac reachable from your iPhone" as CFString, &awakeAssertion)
        } else if !on, awakeAssertion != 0 {
            IOPMAssertionRelease(awakeAssertion)
            awakeAssertion = 0
        }
    }

    // MARK: Apps & clipboard

    static func runningApps() -> [RunningApp] {
        let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .prefix(24)
            .map { app in
                RunningApp(name: app.localizedName ?? "App", bundleID: app.bundleIdentifier!,
                           iconPNG: app.icon.flatMap { pngData($0, size: 64) },
                           isActive: app.bundleIdentifier == frontmost)
            }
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
