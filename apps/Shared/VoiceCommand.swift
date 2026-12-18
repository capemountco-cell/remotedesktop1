import Foundation

/// What a spoken phrase means: text to type, something to do on the Mac, or a question back.
/// Decided by the server (OpenAI) with what's in front on the Mac; `local(_:focus:)` covers the obvious cases offline.
public struct VoiceIntent: Codable, Equatable {
    /// `autopilot`: a job with several steps that needs the screen; `text` holds the job.
    public enum Kind: String, Codable { case type, action, ask, autopilot }

    public struct Step: Codable, Equatable {
        /// open_app, quit_app, open_url, keys, type, wait
        public var type: String
        public var value: String
        public init(type: String, value: String) { self.type = type; self.value = value }
    }

    public var kind: Kind
    /// For `type`: the words to type, cleaned up.
    public var text: String
    /// For `action`: what was done, past tense ("Opened Claude").
    public var title: String
    public var steps: [Step]
    /// Quitting apps, deleting, closing without saving: ask first.
    public var risky: Bool
    /// For `ask`, or the confirmation question for a risky action.
    public var question: String

    public init(kind: Kind, text: String = "", title: String = "", steps: [Step] = [], risky: Bool = false, question: String = "") {
        self.kind = kind; self.text = text; self.title = title; self.steps = steps; self.risky = risky; self.question = question
    }

    public static func type(_ text: String) -> VoiceIntent { VoiceIntent(kind: .type, text: text) }

    /// Phrases that don't need the server: "type: …" always types; "open <installed app>" opens it.
    public static func local(_ phrase: String, focus: FocusInfo?) -> VoiceIntent? {
        let trimmed = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        for prefix in ["type:", "type "] where lower.hasPrefix(prefix) {
            let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : .type(rest)
        }
        for verb in ["open ", "launch ", "start ", "switch to ", "go to "] where lower.hasPrefix(verb) {
            var name = String(lower.dropFirst(verb.count)).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
            for tail in [" app", " application"] where name.hasSuffix(tail) { name = String(name.dropLast(tail.count)) }
            for head in ["the ", "my "] where name.hasPrefix(head) { name = String(name.dropFirst(head.count)) }
            if let app = matchApp(name, in: (focus?.runningApps ?? []) + (focus?.installedApps ?? [])) {
                return VoiceIntent(kind: .action, title: "Opened \(app)", steps: [Step(type: "open_app", value: app)])
            }
        }
        return nil
    }

    /// Finds an app by spoken name: exact, then ignoring spaces, then prefix.
    public static func matchApp(_ spoken: String, in apps: [String]) -> String? {
        let squash: (String) -> String = { $0.lowercased().filter { $0.isLetter || $0.isNumber } }
        let s = squash(spoken)
        guard !s.isEmpty else { return nil }
        if let a = apps.first(where: { $0.lowercased() == spoken.lowercased() }) { return a }
        if let a = apps.first(where: { squash($0) == s }) { return a }
        if s.count >= 3, let a = apps.first(where: { squash($0).hasPrefix(s) }) { return a }
        return nil
    }
}

/// A key press written as text ("cmd+shift+t", "return", "esc", "cmd+space").
public struct KeyCombo: Equatable {
    public var code: UInt16
    public var modifiers: KeyModifiers

    public static func parse(_ text: String) -> KeyCombo? {
        let parts = text.lowercased().replacingOccurrences(of: " ", with: "").split(separator: "+").map(String.init)
        guard let keyName = parts.last, !keyName.isEmpty else { return nil }
        var mods: KeyModifiers = []
        for p in parts.dropLast() {
            switch p {
            case "cmd", "command", "⌘": mods.insert(.command)
            case "shift", "⇧": mods.insert(.shift)
            case "opt", "option", "alt", "⌥": mods.insert(.option)
            case "ctrl", "control", "⌃": mods.insert(.control)
            case "fn": mods.insert(.function)
            default: return nil
            }
        }
        let named: [String: UInt16] = [
            "return": MacKey.returnKey, "enter": MacKey.returnKey, "esc": MacKey.escape, "escape": MacKey.escape,
            "tab": MacKey.tab, "space": MacKey.space, "delete": MacKey.delete, "backspace": MacKey.delete,
            "forwarddelete": MacKey.forwardDelete, "left": MacKey.left, "right": MacKey.right, "up": MacKey.up,
            "down": MacKey.down, "home": MacKey.home, "end": MacKey.end, "pageup": MacKey.pageUp, "pagedown": MacKey.pageDown,
            "f1": MacKey.f1, "f2": MacKey.f2, "f3": MacKey.f3, "f4": MacKey.f4, "f5": MacKey.f5, "f6": MacKey.f6,
            "f7": MacKey.f7, "f8": MacKey.f8, "f9": MacKey.f9, "f10": MacKey.f10, "f11": MacKey.f11, "f12": MacKey.f12,
        ]
        if let code = named[keyName] { return KeyCombo(code: code, modifiers: mods) }
        guard keyName.count == 1, let ch = keyName.first, let k = USKeyMap.key(for: ch) else { return nil }
        if k.shift { mods.insert(.shift) }
        return KeyCombo(code: k.code, modifiers: mods)
    }
}

/// Characters on a US keyboard and the key (plus shift) that makes each one.
public enum USKeyMap {
    private static let plain: [Character: UInt16] = [
        "a": MacKey.a, "b": MacKey.b, "c": MacKey.c, "d": MacKey.d, "e": MacKey.e, "f": MacKey.f, "g": MacKey.g,
        "h": MacKey.h, "i": MacKey.i, "j": MacKey.j, "k": MacKey.k, "l": MacKey.l, "m": MacKey.m, "n": MacKey.n,
        "o": MacKey.o, "p": MacKey.p, "q": MacKey.q, "r": MacKey.r, "s": MacKey.s, "t": MacKey.t, "u": MacKey.u,
        "v": MacKey.v, "w": MacKey.w, "x": MacKey.x, "y": MacKey.y, "z": MacKey.z,
        "1": MacKey.n1, "2": MacKey.n2, "3": MacKey.n3, "4": MacKey.n4, "5": MacKey.n5,
        "6": MacKey.n6, "7": MacKey.n7, "8": MacKey.n8, "9": MacKey.n9, "0": MacKey.n0,
        "`": MacKey.grave, "-": MacKey.minus, "=": MacKey.equal, "[": MacKey.leftBracket, "]": MacKey.rightBracket,
        "\\": MacKey.backslash, ";": MacKey.semicolon, "'": MacKey.quote, ",": MacKey.comma, ".": MacKey.period,
        "/": MacKey.slash, " ": MacKey.space,
    ]
    private static let shifted: [Character: Character] = [
        "~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
        "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/",
    ]

    public static func key(for ch: Character) -> (code: UInt16, shift: Bool)? {
        if let c = plain[ch] { return (c, false) }
        if ch.isUppercase, let lower = ch.lowercased().first, let c = plain[lower] { return (c, true) }
        if let base = shifted[ch], let c = plain[base] { return (c, true) }
        return nil
    }
}
