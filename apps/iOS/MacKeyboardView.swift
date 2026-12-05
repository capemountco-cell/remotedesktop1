import SwiftUI
import UIKit

/// The Mac keyboard on the phone, laid out like the iPhone keyboard: ten keys a row, with the Mac-only keys
/// (esc, tab, ⌃ ⌥ ⌘, arrows) in one strip on top. 123 for numbers and symbols, fn for F1–F12 and media keys.
/// Modifiers (and shift) are sticky: tap once for the next key, tap twice to lock.
struct MacKeyboardView: View {
    let session: SessionController
    var onVoice: () -> Void = {}
    @State private var latched: KeyModifiers = []
    @State private var locked: KeyModifiers = []
    @State private var layer: Layer = .letters
    @AppStorage(Prefs.haptics) private var haptics = true

    enum Layer { case letters, numbers, symbols, fn }

    private var active: KeyModifiers { latched.union(locked) }
    private var shifted: Bool { active.contains(.shift) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let gap: CGFloat = 6
            let stripH: CGFloat = 40
            let rowH = min(54, max(38, (geo.size.height - stripH - 4 * 10) / 4))
            VStack(spacing: 10) {
                strip(width: w, gap: gap, height: stripH)
                switch layer {
                case .letters: letters(width: w, gap: gap, height: rowH)
                case .numbers: numbers(width: w, gap: gap, height: rowH, symbols: false)
                case .symbols: numbers(width: w, gap: gap, height: rowH, symbols: true)
                case .fn: fnKeys(width: w, gap: gap, height: rowH)
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
    }

    // MARK: Rows

    private func strip(width w: CGFloat, gap: CGFloat, height h: CGFloat) -> some View {
        let kw = (w - 8 * gap) / 9
        return HStack(spacing: gap) {
            Key(text: "esc", width: kw, height: h, style: .special, label: "Escape") { tap(MacKey.escape) }
            Key(symbol: "arrow.right.to.line", width: kw, height: h, style: .special, label: "Tab") { tap(MacKey.tab) }
            modifierKey("⌃", .control, "Control", kw, h)
            modifierKey("⌥", .option, "Option", kw, h)
            modifierKey("⌘", .command, "Command", kw, h)
            Key(symbol: "chevron.left", width: kw, height: h, style: .special, label: "Left arrow") { tap(MacKey.left) }
            Key(symbol: "chevron.up", width: kw, height: h, style: .special, label: "Up arrow") { tap(MacKey.up) }
            Key(symbol: "chevron.down", width: kw, height: h, style: .special, label: "Down arrow") { tap(MacKey.down) }
            Key(symbol: "chevron.right", width: kw, height: h, style: .special, label: "Right arrow") { tap(MacKey.right) }
        }
    }

    private func letters(width w: CGFloat, gap: CGFloat, height h: CGFloat) -> some View {
        let kw = (w - 9 * gap) / 10
        let side: CGFloat = min(52, max(40, kw * 1.35))
        let lk = (w - 2 * side - 8 * gap) / 7
        return VStack(spacing: 10) {
            HStack(spacing: gap) { ForEach(Array("qwertyuiop"), id: \.self) { letterKey($0, kw, h) } }
            HStack(spacing: gap) { ForEach(Array("asdfghjkl"), id: \.self) { letterKey($0, kw, h) } }
            HStack(spacing: gap) {
                let on = active.contains(.shift)
                Key(symbol: locked.contains(.shift) ? "capslock.fill" : (on ? "shift.fill" : "shift"),
                    width: side, height: h, style: on ? .on : .special, label: "Shift", pressed: on) {
                    toggle(.shift)
                }
                ForEach(Array("zxcvbnm"), id: \.self) { letterKey($0, lk, h) }
                Key(symbol: "delete.left", width: side, height: h, style: .special, label: "Delete") { tap(MacKey.delete) }
            }
            bottomRow(width: w, gap: gap, height: h, left: "123", leftLabel: "Numbers and symbols") { layer = .numbers }
        }
    }

    private func numbers(width w: CGFloat, gap: CGFloat, height h: CGFloat, symbols: Bool) -> some View {
        let kw = (w - 9 * gap) / 10
        let side: CGFloat = min(52, max(40, kw * 1.35))
        let lk = (w - 2 * side - 6 * gap) / 5
        let row1: [String] = symbols ? ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="] : ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]
        let row2: [String] = symbols ? ["_", "\\", "|", "~", "<", ">", "`", "€", "£", "•"] : ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""]
        return VStack(spacing: 10) {
            HStack(spacing: gap) { ForEach(row1, id: \.self) { charKey($0, kw, h) } }
            HStack(spacing: gap) { ForEach(row2, id: \.self) { charKey($0, kw, h) } }
            HStack(spacing: gap) {
                Key(text: symbols ? "123" : "#+=", width: side, height: h, style: .special,
                    label: symbols ? "Numbers" : "More symbols") { layer = symbols ? .numbers : .symbols }
                ForEach([".", ",", "?", "!", "'"], id: \.self) { charKey($0, lk, h) }
                Key(symbol: "delete.left", width: side, height: h, style: .special, label: "Delete") { tap(MacKey.delete) }
            }
            bottomRow(width: w, gap: gap, height: h, left: "ABC", leftLabel: "Letters") { layer = .letters }
        }
    }

    private func fnKeys(width w: CGFloat, gap: CGFloat, height h: CGFloat) -> some View {
        let kw = (w - 5 * gap) / 6
        let f: [UInt16] = [MacKey.f1, MacKey.f2, MacKey.f3, MacKey.f4, MacKey.f5, MacKey.f6,
                           MacKey.f7, MacKey.f8, MacKey.f9, MacKey.f10, MacKey.f11, MacKey.f12]
        return VStack(spacing: 10) {
            HStack(spacing: gap) { ForEach(0..<6, id: \.self) { i in Key(text: "F\(i + 1)", width: kw, height: h, style: .special) { tap(f[i]) } } }
            HStack(spacing: gap) { ForEach(6..<12, id: \.self) { i in Key(text: "F\(i + 1)", width: kw, height: h, style: .special) { tap(f[i]) } } }
            HStack(spacing: gap) {
                media("sun.min", .brightnessDown, "Brightness down", kw, h)
                media("sun.max", .brightnessUp, "Brightness up", kw, h)
                media("rectangle.3.group", .missionControl, "Mission Control", kw, h)
                Key(symbol: "magnifyingglass", width: kw, height: h, style: .special, label: "Spotlight") { tap(MacKey.space, extra: [.command]) }
                media("backward.fill", .previous, "Previous track", kw, h)
                media("playpause.fill", .playPause, "Play or pause", kw, h)
            }
            HStack(spacing: gap) {
                media("forward.fill", .next, "Next track", kw, h)
                media("speaker.slash.fill", .mute, "Mute", kw, h)
                media("speaker.wave.1.fill", .volumeDown, "Volume down", kw, h)
                media("speaker.wave.3.fill", .volumeUp, "Volume up", kw, h)
                Key(text: "ABC", width: kw * 2 + gap, height: h, style: .special, label: "Back to letters") { layer = .letters }
            }
        }
    }

    private func bottomRow(width w: CGFloat, gap: CGFloat, height h: CGFloat, left: String, leftLabel: String,
                           onLeft: @escaping () -> Void) -> some View {
        let small: CGFloat = min(52, max(40, (w - 9 * gap) / 10 * 1.35))
        let ret: CGFloat = small * 1.9
        let space = w - small * 3 - ret - 4 * gap
        return HStack(spacing: gap) {
            Key(text: left, width: small, height: h, style: .special, label: leftLabel, action: onLeft)
            Key(text: "fn", width: small, height: h, style: layer == .fn ? .on : .special, label: "Function and media keys") {
                layer = layer == .fn ? .letters : .fn
            }
            Key(symbol: "mic", width: small, height: h, style: .special, label: "Voice", action: onVoice)
            Key(text: "space", width: space, height: h, style: .special) { tap(MacKey.space) }
            Key(text: "return", width: ret, height: h, style: .special) { tap(MacKey.returnKey) }
        }
    }

    // MARK: Keys

    private func letterKey(_ c: Character, _ w: CGFloat, _ h: CGFloat) -> some View {
        let shown = shifted ? String(c).uppercased() : String(c)
        return Key(text: shown, width: w, height: h, style: .char, label: shown) {
            guard let k = USKeyMap.key(for: c) else { return }
            tap(k.code)
        }
    }

    private func charKey(_ s: String, _ w: CGFloat, _ h: CGFloat) -> some View {
        Key(text: s, width: w, height: h, style: .char, label: Self.names[s] ?? s) {
            let mods = active.subtracting([.capsLock, .shift])
            if !mods.isEmpty, let ch = s.first, let k = USKeyMap.key(for: ch) {
                // With ⌘ ⌃ ⌥ held, press the real key so shortcuts like ⌘[ work.
                send(k.code, mods.union(k.shift ? [.shift] : []))
            } else {
                feedback()
                session.send(.typeText(s))
                latched = []
            }
        }
    }

    private func modifierKey(_ glyph: String, _ m: KeyModifiers, _ label: String, _ w: CGFloat, _ h: CGFloat) -> some View {
        let on = active.contains(m)
        return Key(text: glyph, width: w, height: h, style: on ? .on : .special, label: label, pressed: on,
                   lockBar: locked.contains(m), fontSize: 19) { toggle(m) }
    }

    private func media(_ symbol: String, _ key: MediaKey, _ label: String, _ w: CGFloat, _ h: CGFloat) -> some View {
        Key(symbol: symbol, width: w, height: h, style: .special, label: label) {
            feedback()
            session.send(.media(key))
        }
    }

    private static let names = [".": "Full stop", ",": "Comma", "?": "Question mark", "!": "Exclamation mark",
                                "'": "Apostrophe", "\"": "Quote", "-": "Hyphen", "/": "Slash", "\\": "Backslash"]

    // MARK: Actions

    /// Tap: next key only. Tap again: lock. Tap a locked key: off.
    private func toggle(_ m: KeyModifiers) {
        feedback()
        if locked.contains(m) { locked.remove(m) }
        else if latched.contains(m) { latched.remove(m); locked.insert(m) }
        else { latched.insert(m) }
    }

    private func tap(_ code: UInt16, extra: KeyModifiers = []) {
        send(code, active.subtracting(.capsLock).union(extra))
    }

    private func send(_ code: UInt16, _ mods: KeyModifiers) {
        feedback()
        session.keyTap(code, mods)
        latched = []
    }

    private func feedback() {
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
    }
}

/// One key: letter keys lighter, special keys darker, an active modifier white.
private struct Key: View {
    enum Style { case char, special, on }
    var text: String? = nil
    var symbol: String? = nil
    let width: CGFloat
    let height: CGFloat
    var style: Style = .char
    var label: String? = nil
    var pressed: Bool? = nil
    var lockBar = false
    var fontSize: CGFloat? = nil
    let action: () -> Void

    init(text: String? = nil, symbol: String? = nil, width: CGFloat, height: CGFloat, style: Style = .char,
         label: String? = nil, pressed: Bool? = nil, lockBar: Bool = false,
         fontSize: CGFloat? = nil, action: @escaping () -> Void) {
        self.text = text; self.symbol = symbol; self.width = max(width, 1); self.height = height; self.style = style
        self.label = label; self.pressed = pressed; self.lockBar = lockBar;
        self.fontSize = fontSize; self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(background)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(style == .on ? Color.clear : DeskTheme.hairline))
                Group {
                    if let symbol {
                        Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                    } else if let text {
                        Text(text)
                            .font(.system(size: fontSize ?? (style == .char ? 22 : 15), weight: .regular))
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .foregroundStyle(style == .on ? DeskTheme.background : DeskTheme.textPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if lockBar {
                    Capsule().fill(DeskTheme.background).frame(width: 14, height: 2).padding(.bottom, 5)
                }
            }
            .frame(width: width, height: height)
        }
        .buttonStyle(KeyPressStyle())
        .accessibilityLabel(label ?? text ?? symbol ?? "key")
        .accessibilityAddTraits(pressed == true ? .isSelected : [])
    }

    private var background: Color {
        switch style {
        case .char: return DeskTheme.key           // #333337
        case .special: return DeskTheme.panelRaised  // #222225
        case .on: return DeskTheme.textPrimary
        }
    }
}

struct KeyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.15 : 0)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.06), value: configuration.isPressed)
    }
}

struct Chip: View {
    let text: String
    let selected: Bool
    var body: some View {
        Text(text)
            .font(DeskType.label)
            .foregroundStyle(selected ? DeskTheme.background : DeskTheme.textSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(selected ? DeskTheme.textPrimary : DeskTheme.panelRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : DeskTheme.hairlineStrong))
            .frame(minHeight: 32)
    }
}
