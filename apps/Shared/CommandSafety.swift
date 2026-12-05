import Foundation

/// Rules for shell commands the Geek Squad assistant asks to run on the Mac. Applied on the Mac (authoritative)
/// and shown on the iPhone before the user approves.
public enum CommandSafety {
    public enum Verdict: Equatable {
        case allowed
        case blocked(String)
    }

    private static let blockedPatterns: [(String, String)] = [
        (#"\brm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(/|~|\$HOME|/\*)\s*($|;|&|\|)"#, "Deleting your whole disk or home folder"),
        (#"\bdiskutil\s+(erase|zero|secureErase|partitionDisk|apfs\s+delete)"#, "Erasing or repartitioning a disk"),
        (#"\bcsrutil\b"#, "Changing System Integrity Protection"),
        (#"\bspctl\s+--master-disable"#, "Turning off Gatekeeper"),
        (#"\bmkfs|\bdd\s+[^;]*of=/dev/"#, "Writing directly to a disk device"),
        (#"\bsecurity\s+(dump-keychain|find-generic-password|find-internet-password|export)"#, "Reading saved passwords"),
        (#":\(\)\s*\{\s*:\s*\|\s*:\s*&\s*\}\s*;\s*:"#, "Fork bomb"),
        (#"\b(curl|wget)\b[^|;]*\|\s*(sudo\s+)?(ba|z|da)?sh\b"#, "Running a script straight from the internet"),
        (#"\bnvram\s+[^-]"#, "Changing firmware settings"),
        (#"\bfdesetup\s+(disable|removerecovery)"#, "Turning off FileVault"),
    ]

    public static func check(_ command: String) -> Verdict {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .blocked("Empty command") }
        if trimmed.count > 4000 { return .blocked("Command is too long") }
        for (pattern, reason) in blockedPatterns {
            if trimmed.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
                return .blocked(reason)
            }
        }
        return .allowed
    }

    /// Strips a leading "sudo" (admin runs go through the macOS password prompt instead).
    public static func stripSudo(_ command: String) -> (command: String, hadSudo: Bool) {
        let t = command.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("sudo ") {
            var rest = String(t.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            while rest.hasPrefix("-") { // drop sudo flags such as -n / -S
                rest = rest.split(separator: " ", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
            }
            return (rest, true)
        }
        return (t, false)
    }

    /// The argv used to run a command. Admin commands use AppleScript's "with administrator privileges",
    /// which shows the standard macOS password dialog on the Mac's screen (visible and answerable through Desk).
    public static func launchArguments(command: String, admin: Bool) -> [String] {
        if admin {
            let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            return ["/usr/bin/osascript", "-e", "do shell script \"\(escaped)\" with administrator privileges"]
        }
        return ["/bin/zsh", "-l", "-c", command]
    }

    /// Keeps the beginning and the end of long output.
    public static func truncate(_ output: String, limit: Int = 12000) -> String {
        guard output.count > limit else { return output }
        let head = output.prefix(limit * 2 / 3)
        let tail = output.suffix(limit / 3)
        return "\(head)\n… [\(output.count - limit) characters trimmed] …\n\(tail)"
    }

    public enum Risk: String, Codable, CaseIterable {
        case readOnly = "read_only", low, medium, high

        public var label: String {
            switch self {
            case .readOnly: return "Read only"
            case .low: return "Low risk"
            case .medium: return "Changes settings"
            case .high: return "High risk"
            }
        }
    }
}
