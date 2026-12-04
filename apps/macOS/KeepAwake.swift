import Foundation
import IOKit.pwr_mgt
import ServiceManagement

/// How hard Desk keeps this Mac awake so the iPhone can always reach it.
enum AwakeMode: String, CaseIterable, Identifiable {
    case off, system, systemAndDisplay, lidClosed
    var id: String { rawValue }

    var menuTitle: String {
        switch self {
        case .off: return "Turn Off - Allow Sleep"
        case .system: return "Keep System Awake"
        case .systemAndDisplay: return "Keep System + Display Awake"
        case .lidClosed: return "Keep Awake with Lid Closed"
        }
    }

    /// For the compact picker in Desk's window.
    var shortTitle: String {
        switch self {
        case .off: return "Off"
        case .system: return "System"
        case .systemAndDisplay: return "System + display"
        case .lidClosed: return "Lid closed too"
        }
    }

    var statusText: String {
        switch self {
        case .off: return "Off"
        case .system: return "System awake"
        case .systemAndDisplay: return "System + display awake"
        case .lidClosed: return "Awake, even with the lid closed"
        }
    }

    var detail: String {
        switch self {
        case .off: return "Your Mac sleeps as usual. Your iPhone can't reach it while it sleeps."
        case .system: return "Your Mac stays reachable; the screen may still turn off."
        case .systemAndDisplay: return "Your Mac and its screen stay on."
        case .lidClosed: return "Your MacBook keeps running with the lid closed. Asks for your password once."
        }
    }
}

/// Holds the power assertions for the chosen `AwakeMode`, and the lid-closed setting (`pmset disablesleep`).
enum KeepAwake {
    private static var systemAssertion: IOPMAssertionID = 0
    private static var displayAssertion: IOPMAssertionID = 0

    /// Applies a mode. Returns false if the lid-closed step was refused (password cancelled).
    @discardableResult
    static func apply(_ mode: AwakeMode, previous: AwakeMode?) -> Bool {
        let wantSystem = mode != .off
        let wantDisplay = mode == .systemAndDisplay || mode == .lidClosed
        set(&systemAssertion, on: wantSystem, type: kIOPMAssertionTypePreventUserIdleSystemSleep)
        set(&displayAssertion, on: wantDisplay, type: kIOPMAssertionTypePreventUserIdleDisplaySleep)

        if mode == .lidClosed, !sleepDisabled {
            return setSleepDisabled(true)
        }
        if mode != .lidClosed, previous == .lidClosed || (previous == nil && sleepDisabledByDesk) {
            setSleepDisabled(false)
        }
        return true
    }

    private static func set(_ id: inout IOPMAssertionID, on: Bool, type: String) {
        if on, id == 0 {
            IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "Desk keeps your Mac reachable from your iPhone" as CFString, &id)
        } else if !on, id != 0 {
            IOPMAssertionRelease(id)
            id = 0
        }
    }

    /// Whether macOS sleep is disabled system-wide (what keeps a closed MacBook running).
    static var sleepDisabled: Bool {
        let out = MacSystem.run(["/usr/bin/pmset", "-g"]).output
        return out.split(separator: "\n").contains { $0.contains("SleepDisabled") && $0.trimmingCharacters(in: .whitespaces).hasSuffix("1") }
    }

    private static let byDeskKey = "keepAwake.sleepDisabledByDesk"
    private static var sleepDisabledByDesk: Bool {
        get { UserDefaults.standard.bool(forKey: byDeskKey) }
        set { UserDefaults.standard.set(newValue, forKey: byDeskKey) }
    }

    /// `pmset -a disablesleep 1|0` with the Mac's own administrator prompt.
    @discardableResult
    private static func setSleepDisabled(_ on: Bool) -> Bool {
        let script = "do shell script \"/usr/bin/pmset -a disablesleep \(on ? 1 : 0)\" with administrator privileges " +
            "with prompt \"Desk needs your password to keep this Mac awake with the lid closed.\""
        let ok = MacSystem.run(["/usr/bin/osascript", "-e", script]).exitCode == 0
        if ok { sleepDisabledByDesk = on }
        return ok
    }

    /// Undo the lid-closed setting when Desk quits, so the Mac isn't left unable to sleep.
    static func restoreOnQuit(_ mode: AwakeMode) {
        if mode == .lidClosed, sleepDisabledByDesk { setSleepDisabled(false) }
    }
}

/// Start Desk when you log in (macOS 13+ login items).
enum LoginItem {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Desk login item: \(error.localizedDescription)")
        }
    }
}
