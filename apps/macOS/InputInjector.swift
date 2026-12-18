import AppKit
import CoreGraphics

/// Turns Desk input messages into real mouse and keyboard events (needs Accessibility permission).
final class InputInjector {
    var displayID: CGDirectDisplayID = CGMainDisplayID()
    private let source = CGEventSource(stateID: .hidSystemState)
    private var buttonsDown = Set<MouseButton>()
    private var heldModifiers = KeyModifiers()

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Stamped on every event Desk posts, so the Mac can tell Desk's input from a person at the Mac
    /// (Autopilot stops when someone there moves the mouse or presses Esc twice).
    static let marker: Int64 = 0x4445_534B // "DESK"

    /// When Desk last posted an event (system uptime).
    static var lastPostTime: TimeInterval = 0

    private func post(_ e: CGEvent) {
        Self.lastPostTime = ProcessInfo.processInfo.systemUptime
        e.setIntegerValueField(.eventSourceUserData, value: Self.marker)
        e.post(tap: .cghidEventTap)
    }

    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private var bounds: CGRect { CGDisplayBounds(displayID) }

    /// Where Desk last put the pointer. macOS moves the real cursor a moment after a posted move, so reading the
    /// cursor back right away returns the OLD spot: a tap's click then landed where the previous tap was.
    private var lastPost: (point: CGPoint, at: TimeInterval)?

    private var location: CGPoint {
        if let last = lastPost, ProcessInfo.processInfo.systemUptime - last.at < 2 { return last.point }
        return CGEvent(source: nil)?.location ?? CGPoint(x: bounds.midX, y: bounds.midY)
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        let b = bounds
        return CGPoint(x: min(max(p.x, b.minX), b.maxX - 1), y: min(max(p.y, b.minY), b.maxY - 1))
    }

    // MARK: Mouse

    func moveBy(dx: Double, dy: Double) {
        let p = location
        postMove(to: clamp(CGPoint(x: p.x + dx, y: p.y + dy)))
    }

    /// x, y are 0...1 across the streamed display. Only taps on the Mac's picture jump the pointer, and a tap never
    /// drags: a button left down (a trackpad drag whose release got lost) is let go first, or the jump would be
    /// posted as a drag and pull whatever window sat under the pointer across the screen.
    func moveTo(x: Double, y: Double) {
        releaseAll()
        let b = bounds
        // Aim at the centre of the Mac pixel the finger landed on, not its corner.
        let px = (x * b.width).rounded(.down) + 0.5, py = (y * b.height).rounded(.down) + 0.5
        let aimed = clamp(CGPoint(x: b.minX + px, y: b.minY + py))
        postMove(to: clamp(TapTargeting.snap(aimed)))
        jumpedAt = ProcessInfo.processInfo.systemUptime
    }

    /// When the pointer last jumped to a tap. Apps hit-test against the pointer position they last saw, so a press
    /// posted in the same instant as the jump can land on whatever was under the OLD position.
    private var jumpedAt: TimeInterval = 0

    /// Lets go of every button Desk is holding down. Called before a tap, and when the phone disconnects.
    func releaseAll() {
        for b in buttonsDown { button(b, down: false) }
    }

    private func postMove(to p: CGPoint) {
        let type: CGEventType
        let button: CGMouseButton
        if buttonsDown.contains(.left) { type = .leftMouseDragged; button = .left }
        else if buttonsDown.contains(.right) { type = .rightMouseDragged; button = .right }
        else { type = .mouseMoved; button = .left }
        lastPost = (p, ProcessInfo.processInfo.systemUptime)
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: button) else { return }
        e.flags = cgFlags(heldModifiers)
        post(e)
    }

    private func types(for b: MouseButton) -> (down: CGEventType, up: CGEventType, button: CGMouseButton) {
        switch b {
        case .left: return (.leftMouseDown, .leftMouseUp, .left)
        case .right: return (.rightMouseDown, .rightMouseUp, .right)
        case .middle: return (.otherMouseDown, .otherMouseUp, .center)
        }
    }

    func button(_ b: MouseButton, down: Bool) {
        let t = types(for: b)
        if down { buttonsDown.insert(b) } else if buttonsDown.remove(b) == nil { return }
        guard let e = CGEvent(mouseEventSource: source, mouseType: down ? t.down : t.up,
                              mouseCursorPosition: location, mouseButton: t.button) else { return }
        e.flags = cgFlags(heldModifiers)
        post(e)
    }

    /// count = 2 on the second click of a double click, so macOS sees a real double click.
    func click(_ b: MouseButton, count: Int) {
        releaseAll()
        let t = types(for: b)
        let p = location
        let settle = 0.015 - (ProcessInfo.processInfo.systemUptime - jumpedAt)
        if settle > 0 { usleep(useconds_t(settle * 1_000_000)) }
        lastPost = (p, ProcessInfo.processInfo.systemUptime)
        for type in [t.down, t.up] {
            guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: t.button) else { continue }
            e.setIntegerValueField(.mouseEventClickState, value: Int64(max(1, min(count, 3))))
            e.flags = cgFlags(heldModifiers)
            post(e)
            // Some apps drop a press and release that arrive in the same instant.
            if type == t.down { usleep(12_000) }
        }
    }

    func scroll(dx: Double, dy: Double) {
        guard let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                              wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0) else { return }
        post(e)
    }

    // MARK: Keyboard

    func key(_ code: UInt16, down: Bool, modifiers: KeyModifiers) {
        if let m = MacKey.modifier(for: code) {
            if m == .capsLock {
                if down { heldModifiers.formSymmetricDifference(.capsLock) }
            } else if down { heldModifiers.insert(m) } else { heldModifiers.remove(m) }
            guard let e = CGEvent(source: source) else { return }
            e.type = .flagsChanged
            e.setIntegerValueField(.keyboardEventKeycode, value: Int64(code))
            e.flags = cgFlags(heldModifiers)
            post(e)
            return
        }
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.flags = cgFlags(heldModifiers.union(modifiers), forKey: code)
        post(e)
    }

    func tap(_ code: UInt16, modifiers: KeyModifiers) {
        // Press the modifier keys too, so apps that watch flagsChanged (and shortcuts like ⌘Tab) behave.
        let mods = modifierCodes(modifiers)
        for m in mods { modifierEvent(m, flags: modifiers) }
        key(code, down: true, modifiers: modifiers)
        key(code, down: false, modifiers: modifiers)
        for m in mods.reversed() { modifierEvent(m, flags: []) }
    }

    private func modifierCodes(_ m: KeyModifiers) -> [UInt16] {
        var codes: [UInt16] = []
        if m.contains(.command) { codes.append(MacKey.command) }
        if m.contains(.shift) { codes.append(MacKey.shift) }
        if m.contains(.option) { codes.append(MacKey.option) }
        if m.contains(.control) { codes.append(MacKey.control) }
        return codes
    }

    private func modifierEvent(_ code: UInt16, flags: KeyModifiers) {
        guard let e = CGEvent(source: source) else { return }
        e.type = .flagsChanged
        e.setIntegerValueField(.keyboardEventKeycode, value: Int64(code))
        e.flags = cgFlags(flags.union(heldModifiers))
        post(e)
    }

    func type(_ text: String) {
        let units = Array(text.utf16)
        var i = 0
        while i < units.count {
            let chunk = Array(units[i..<min(i + 16, units.count)])
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                e.flags = []
                chunk.withUnsafeBufferPointer { buf in
                    e.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: buf.baseAddress)
                }
                post(e)
            }
            i += 16
            usleep(2000)
        }
    }

    private func cgFlags(_ m: KeyModifiers, forKey code: UInt16? = nil) -> CGEventFlags {
        var f = CGEventFlags()
        if m.contains(.shift) { f.insert(.maskShift) }
        if m.contains(.control) { f.insert(.maskControl) }
        if m.contains(.option) { f.insert(.maskAlternate) }
        if m.contains(.command) { f.insert(.maskCommand) }
        if m.contains(.capsLock) { f.insert(.maskAlphaShift) }
        if m.contains(.function) { f.insert(.maskSecondaryFn) }
        if let code, [MacKey.left, MacKey.right, MacKey.up, MacKey.down, MacKey.home, MacKey.end,
                      MacKey.pageUp, MacKey.pageDown, MacKey.forwardDelete].contains(code) {
            f.insert(.maskNumericPad); f.insert(.maskSecondaryFn)
        }
        return f
    }

    // MARK: Media & system keys

    func media(_ key: MediaKey) {
        let nx: Int
        switch key {
        case .volumeUp: nx = 0
        case .volumeDown: nx = 1
        case .brightnessUp: nx = 2
        case .brightnessDown: nx = 3
        case .mute: nx = 7
        case .playPause: nx = 16
        case .next: nx = 17
        case .previous: nx = 18
        case .missionControl:
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
            return
        case .launchpad:
            let apps = URL(fileURLWithPath: "/System/Applications/Apps.app")
            let launchpad = URL(fileURLWithPath: "/System/Applications/Launchpad.app")
            NSWorkspace.shared.open(FileManager.default.fileExists(atPath: apps.path) ? apps : launchpad)
            return
        }
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = (nx << 16) | ((down ? 0xa : 0xb) << 8)
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    /// ⌃⌘Q — the system "Lock Screen" shortcut.
    static func lockScreen() {
        InputInjector().tap(MacKey.q, modifiers: [.control, .command])
    }
}
