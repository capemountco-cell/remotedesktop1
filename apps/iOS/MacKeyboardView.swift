import SwiftUI
import UIKit

/// A full Mac keyboard (US ANSI) drawn on the phone, like the reference design.
/// Modifiers are sticky: tap once for the next key, tap twice to lock.
struct MacKeyboardView: View {
    let session: SessionController
    @State private var latched: KeyModifiers = []
    @State private var locked: KeyModifiers = []
    @State private var showFunctionKeys = false
    @AppStorage(Prefs.haptics) private var haptics = true

    private struct K: Identifiable {
        let id = UUID()
        let label: String
        var shifted: String? = nil
        var code: UInt16
        var width: CGFloat = 1
        var symbol: String? = nil
        var modifier: KeyModifiers? = nil
        var media: MediaKey? = nil
    }

    private var systemRow: [K] {
        [K(label: "esc", code: MacKey.escape),
         K(label: "", code: 0, symbol: "sun.min", media: .brightnessDown),
         K(label: "", code: 0, symbol: "sun.max", media: .brightnessUp),
         K(label: "", code: 0, symbol: "rectangle.3.group", media: .missionControl),
         K(label: "", code: MacKey.space, symbol: "magnifyingglass", modifier: nil),
         K(label: "", code: 0, symbol: "square.grid.3x3", media: .launchpad),
         K(label: "", code: 0, symbol: "backward.fill", media: .previous),
         K(label: "", code: 0, symbol: "playpause.fill", media: .playPause),
         K(label: "", code: 0, symbol: "forward.fill", media: .next),
         K(label: "", code: 0, symbol: "speaker.slash.fill", media: .mute),
         K(label: "", code: 0, symbol: "speaker.wave.1.fill", media: .volumeDown),
         K(label: "", code: 0, symbol: "speaker.wave.3.fill", media: .volumeUp)]
    }

    private var functionRow: [K] {
        [K(label: "esc", code: MacKey.escape)] +
        zip(1...12, [MacKey.f1, MacKey.f2, MacKey.f3, MacKey.f4, MacKey.f5, MacKey.f6, MacKey.f7, MacKey.f8,
                     MacKey.f9, MacKey.f10, MacKey.f11, MacKey.f12]).map { K(label: "F\($0)", code: $1) }
    }

    private var rows: [[K]] {
        let numbers: [K] = [
            K(label: "`", shifted: "~", code: MacKey.grave), K(label: "1", shifted: "!", code: MacKey.n1),
            K(label: "2", shifted: "@", code: MacKey.n2), K(label: "3", shifted: "#", code: MacKey.n3),
            K(label: "4", shifted: "$", code: MacKey.n4), K(label: "5", shifted: "%", code: MacKey.n5),
            K(label: "6", shifted: "^", code: MacKey.n6), K(label: "7", shifted: "&", code: MacKey.n7),
            K(label: "8", shifted: "*", code: MacKey.n8), K(label: "9", shifted: "(", code: MacKey.n9),
            K(label: "0", shifted: ")", code: MacKey.n0), K(label: "-", shifted: "_", code: MacKey.minus),
            K(label: "=", shifted: "+", code: MacKey.equal),
            K(label: "", code: MacKey.delete, width: 1.5, symbol: "delete.left"),
        ]
        var top: [K] = [K(label: "tab", code: MacKey.tab, width: 1.5)]
        top.append(contentsOf: letters("qwertyuiop"))
        top.append(K(label: "[", shifted: "{", code: MacKey.leftBracket))
        top.append(K(label: "]", shifted: "}", code: MacKey.rightBracket))
        top.append(K(label: "\\", shifted: "|", code: MacKey.backslash))

        var home: [K] = [K(label: "caps", code: MacKey.capsLock, width: 1.75, modifier: .capsLock)]
        home.append(contentsOf: letters("asdfghjkl"))
        home.append(K(label: ";", shifted: ":", code: MacKey.semicolon))
        home.append(K(label: "'", shifted: "\"", code: MacKey.quote))
        home.append(K(label: "return", code: MacKey.returnKey, width: 1.75))

        var bottom: [K] = [K(label: "shift", code: MacKey.shift, width: 2.25, symbol: "shift", modifier: .shift)]
        bottom.append(contentsOf: letters("zxcvbnm"))
        bottom.append(K(label: ",", shifted: "<", code: MacKey.comma))
        bottom.append(K(label: ".", shifted: ">", code: MacKey.period))
        bottom.append(K(label: "/", shifted: "?", code: MacKey.slash))
        bottom.append(K(label: "shift", code: MacKey.rightShift, width: 2.25, symbol: "shift", modifier: .shift))

        let space: [K] = [
            K(label: "fn", code: MacKey.function, modifier: .function),
            K(label: "control", code: MacKey.control, width: 1.1, symbol: "control", modifier: .control),
            K(label: "option", code: MacKey.option, width: 1.1, symbol: "option", modifier: .option),
            K(label: "command", code: MacKey.command, width: 1.35, symbol: "command", modifier: .command),
            K(label: " ", code: MacKey.space, width: 4.2),
            K(label: "command", code: MacKey.rightCommand, width: 1.35, symbol: "command", modifier: .command),
            K(label: "option", code: MacKey.rightOption, width: 1.1, symbol: "option", modifier: .option),
            K(label: "", code: MacKey.left, symbol: "arrowtriangle.left.fill"),
            K(label: "", code: MacKey.up, symbol: "arrowtriangle.up.fill"),
            K(label: "", code: MacKey.right, symbol: "arrowtriangle.right.fill"),
        ]
        return [numbers, top, home, bottom, space]
    }

    private func letters(_ s: String) -> [K] {
        let map: [Character: UInt16] = [
            "a": MacKey.a, "b": MacKey.b, "c": MacKey.c, "d": MacKey.d, "e": MacKey.e, "f": MacKey.f, "g": MacKey.g,
            "h": MacKey.h, "i": MacKey.i, "j": MacKey.j, "k": MacKey.k, "l": MacKey.l, "m": MacKey.m, "n": MacKey.n,
            "o": MacKey.o, "p": MacKey.p, "q": MacKey.q, "r": MacKey.r, "s": MacKey.s, "t": MacKey.t, "u": MacKey.u,
            "v": MacKey.v, "w": MacKey.w, "x": MacKey.x, "y": MacKey.y, "z": MacKey.z,
        ]
        return s.map { K(label: String($0), shifted: String($0).uppercased(), code: map[$0]!) }
    }

    private var active: KeyModifiers { latched.union(locked) }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Chip(text: "US ANSI", selected: false)
                Button { showFunctionKeys.toggle() } label: { Chip(text: "F1–F12", selected: showFunctionKeys) }
                    .accessibilityLabel(showFunctionKeys ? "Show system keys" : "Show function keys")
                Spacer()
                if !active.isEmpty {
                    Text(modifierText(active)).font(.system(size: 13, weight: .semibold)).foregroundStyle(DeskTheme.accent)
                }
            }
            .padding(.horizontal, 4)
            GeometryReader { geo in
                let rowsAll = [showFunctionKeys ? functionRow : systemRow] + rows
                let spacing: CGFloat = 5
                let rowHeight = (geo.size.height - spacing * CGFloat(rowsAll.count - 1)) / CGFloat(rowsAll.count)
                VStack(spacing: spacing) {
                    ForEach(Array(rowsAll.enumerated()), id: \.offset) { idx, row in
                        let units = row.reduce(0) { $0 + $1.width }
                        let unit = (geo.size.width - spacing * CGFloat(row.count - 1)) / units
                        HStack(spacing: spacing) {
                            ForEach(row) { k in
                                if k.code == MacKey.up {
                                    // Up/down stacked in one slot, like a MacBook.
                                    VStack(spacing: 2) {
                                        keyButton(k, small: true)
                                        keyButton(K(label: "", code: MacKey.down, symbol: "arrowtriangle.down.fill"), small: true)
                                    }
                                    .frame(width: unit * 1, height: rowHeight)
                                } else {
                                    keyButton(k, small: idx == 0)
                                        .frame(width: unit * k.width, height: rowHeight)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func modifierText(_ m: KeyModifiers) -> String {
        var s = ""
        if m.contains(.control) { s += "⌃" }
        if m.contains(.option) { s += "⌥" }
        if m.contains(.shift) { s += "⇧" }
        if m.contains(.command) { s += "⌘" }
        if m.contains(.function) { s += "fn" }
        if m.contains(.capsLock) { s += " ⇪" }
        return s
    }

    @ViewBuilder
    private func keyButton(_ k: K, small: Bool) -> some View {
        let isOn = k.modifier.map { active.contains($0) } ?? false
        let isLocked = k.modifier.map { locked.contains($0) } ?? false
        Button {
            press(k)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isOn ? DeskTheme.accent.opacity(isLocked ? 0.95 : 0.6) : DeskTheme.key)
                VStack(spacing: 1) {
                    if let sym = k.symbol {
                        Image(systemName: sym).font(.system(size: small ? 12 : 14, weight: .medium))
                        if k.modifier != nil, !small, k.label.count > 2 {
                            Text(k.label).font(.system(size: 8))
                        }
                    } else {
                        let showShifted = active.contains(.shift) || active.contains(.capsLock)
                        Text(showShifted ? (k.shifted ?? k.label) : k.label)
                            .font(.system(size: k.label.count > 1 ? 11 : (small ? 13 : 17), weight: .regular))
                    }
                }
                .foregroundStyle(DeskTheme.textPrimary)
            }
        }
        .buttonStyle(KeyPressStyle())
        .accessibilityLabel(k.label.isEmpty ? (k.symbol ?? "key") : k.label)
    }

    private func press(_ k: K) {
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
        if let media = k.media {
            session.send(.media(media))
            return
        }
        if k.symbol == "magnifyingglass" {
            session.keyTap(MacKey.space, [.command])
            return
        }
        if let m = k.modifier {
            if m == .capsLock {
                if locked.contains(.capsLock) { locked.remove(.capsLock) } else { locked.insert(.capsLock) }
                session.keyTap(MacKey.capsLock)
                return
            }
            if locked.contains(m) { locked.remove(m) }
            else if latched.contains(m) { latched.remove(m); locked.insert(m) }
            else { latched.insert(m) }
            return
        }
        var mods = active
        mods.remove(.capsLock)
        // Letters with caps lock: the Mac applies caps lock itself.
        session.keyTap(k.code, mods)
        latched = []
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
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(selected ? Color.white : DeskTheme.accent)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(selected ? DeskTheme.accent : DeskTheme.accent.opacity(0.16), in: Capsule())
            .frame(minHeight: 32)
    }
}
