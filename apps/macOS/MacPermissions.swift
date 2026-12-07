import AppKit
import ApplicationServices

/// The two macOS permissions Desk needs.
enum DeskPermission: CaseIterable {
    case screen, accessibility

    /// The TCC service name `tccutil` uses.
    var service: String { self == .screen ? "ScreenCapture" : "Accessibility" }
    var pane: String { self == .screen ? "Privacy_ScreenCapture" : "Privacy_Accessibility" }
    var granted: Bool { self == .screen ? ScreenStreamer.hasPermission : InputInjector.isTrusted }

    func request() {
        if self == .screen { ScreenStreamer.requestPermission() } else { InputInjector.requestTrust() }
    }
}

/// Desk is ad-hoc signed, so every new build looks like a different app to macOS. The old switch in
/// System Settings stays "on" but no longer applies. The cure is what you'd do by hand: remove Desk from the
/// list and let macOS ask again. Desk does that itself.
enum MacPermissions {
    /// Clear Desk's stale entry, ask again, and open the right page of System Settings.
    static func repair(_ p: DeskPermission) {
        reset(p)
        p.request()
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(p.pane)") {
            NSWorkspace.shared.open(u)
        }
    }

    private static func reset(_ p: DeskPermission) {
        guard let id = Bundle.main.bundleIdentifier else { return }
        _ = MacSystem.run(["/usr/bin/tccutil", "reset", p.service, id])
    }

    private static let fingerprintKey = "permissions.buildFingerprint"

    /// Identifies this copy of Desk: changes whenever Desk is replaced by another build.
    static var buildFingerprint: String {
        let exe = Bundle.main.executableURL
        let attrs = exe.flatMap { try? FileManager.default.attributesOfItem(atPath: $0.path) }
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let date = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "\(version)-\(size)-\(Int(date))"
    }

    /// At launch after an update: for each permission that isn't working, start it over so macOS asks afresh.
    /// Returns the permissions that were started over.
    @discardableResult
    static func healAfterUpdate() -> [DeskPermission] {
        let now = buildFingerprint
        let previous = UserDefaults.standard.string(forKey: fingerprintKey)
        UserDefaults.standard.set(now, forKey: fingerprintKey)
        guard let previous, previous != now else { return [] }
        let stale = DeskPermission.allCases.filter { !$0.granted }
        for p in stale { reset(p) }
        // Ask one at a time; Screen Recording first because without it the iPhone sees nothing.
        stale.first?.request()
        return stale
    }
}
