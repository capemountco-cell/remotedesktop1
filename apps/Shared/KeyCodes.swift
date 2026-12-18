import Foundation

/// macOS virtual key codes (kVK_* from Carbon's Events.h), so the iPhone never needs Carbon.
public enum MacKey {
    public static let a: UInt16 = 0x00, s: UInt16 = 0x01, d: UInt16 = 0x02, f: UInt16 = 0x03, h: UInt16 = 0x04
    public static let g: UInt16 = 0x05, z: UInt16 = 0x06, x: UInt16 = 0x07, c: UInt16 = 0x08, v: UInt16 = 0x09
    public static let isoSection: UInt16 = 0x0A
    public static let b: UInt16 = 0x0B, q: UInt16 = 0x0C, w: UInt16 = 0x0D, e: UInt16 = 0x0E, r: UInt16 = 0x0F
    public static let y: UInt16 = 0x10, t: UInt16 = 0x11
    public static let n1: UInt16 = 0x12, n2: UInt16 = 0x13, n3: UInt16 = 0x14, n4: UInt16 = 0x15, n6: UInt16 = 0x16
    public static let n5: UInt16 = 0x17, equal: UInt16 = 0x18, n9: UInt16 = 0x19, n7: UInt16 = 0x1A
    public static let minus: UInt16 = 0x1B, n8: UInt16 = 0x1C, n0: UInt16 = 0x1D, rightBracket: UInt16 = 0x1E
    public static let o: UInt16 = 0x1F, u: UInt16 = 0x20, leftBracket: UInt16 = 0x21, i: UInt16 = 0x22, p: UInt16 = 0x23
    public static let returnKey: UInt16 = 0x24, l: UInt16 = 0x25, j: UInt16 = 0x26, quote: UInt16 = 0x27
    public static let k: UInt16 = 0x28, semicolon: UInt16 = 0x29, backslash: UInt16 = 0x2A, comma: UInt16 = 0x2B
    public static let slash: UInt16 = 0x2C, n: UInt16 = 0x2D, m: UInt16 = 0x2E, period: UInt16 = 0x2F
    public static let tab: UInt16 = 0x30, space: UInt16 = 0x31, grave: UInt16 = 0x32, delete: UInt16 = 0x33
    public static let escape: UInt16 = 0x35, rightCommand: UInt16 = 0x36, command: UInt16 = 0x37
    public static let shift: UInt16 = 0x38, capsLock: UInt16 = 0x39, option: UInt16 = 0x3A, control: UInt16 = 0x3B
    public static let rightShift: UInt16 = 0x3C, rightOption: UInt16 = 0x3D, rightControl: UInt16 = 0x3E
    public static let function: UInt16 = 0x3F
    public static let f1: UInt16 = 0x7A, f2: UInt16 = 0x78, f3: UInt16 = 0x63, f4: UInt16 = 0x76, f5: UInt16 = 0x60
    public static let f6: UInt16 = 0x61, f7: UInt16 = 0x62, f8: UInt16 = 0x64, f9: UInt16 = 0x65, f10: UInt16 = 0x6D
    public static let f11: UInt16 = 0x67, f12: UInt16 = 0x6F
    public static let home: UInt16 = 0x73, pageUp: UInt16 = 0x74, forwardDelete: UInt16 = 0x75, end: UInt16 = 0x77
    public static let pageDown: UInt16 = 0x79, left: UInt16 = 0x7B, right: UInt16 = 0x7C, down: UInt16 = 0x7D, up: UInt16 = 0x7E

    public static let modifierKeys: Set<UInt16> = [command, rightCommand, shift, rightShift, option, rightOption,
                                                   control, rightControl, function, capsLock]

    /// The modifier flag a modifier key represents (nil for normal keys).
    public static func modifier(for code: UInt16) -> KeyModifiers? {
        switch code {
        case command, rightCommand: return .command
        case shift, rightShift: return .shift
        case option, rightOption: return .option
        case control, rightControl: return .control
        case function: return .function
        case capsLock: return .capsLock
        default: return nil
        }
    }
}

/// Maps USB HID keyboard usages (what iOS reports for hardware keyboards, UIKeyboardHIDUsage) to Mac key codes.
public enum HIDKeyMap {
    private static let letters: [UInt16] = [
        MacKey.a, MacKey.b, MacKey.c, MacKey.d, MacKey.e, MacKey.f, MacKey.g, MacKey.h, MacKey.i, MacKey.j,
        MacKey.k, MacKey.l, MacKey.m, MacKey.n, MacKey.o, MacKey.p, MacKey.q, MacKey.r, MacKey.s, MacKey.t,
        MacKey.u, MacKey.v, MacKey.w, MacKey.x, MacKey.y, MacKey.z,
    ]
    private static let digits: [UInt16] = [MacKey.n1, MacKey.n2, MacKey.n3, MacKey.n4, MacKey.n5,
                                           MacKey.n6, MacKey.n7, MacKey.n8, MacKey.n9, MacKey.n0]
    private static let fkeys: [UInt16] = [MacKey.f1, MacKey.f2, MacKey.f3, MacKey.f4, MacKey.f5, MacKey.f6,
                                          MacKey.f7, MacKey.f8, MacKey.f9, MacKey.f10, MacKey.f11, MacKey.f12]

    public static func macKeyCode(forHIDUsage usage: Int) -> UInt16? {
        switch usage {
        case 0x04...0x1D: return letters[usage - 0x04]
        case 0x1E...0x27: return digits[usage - 0x1E]
        case 0x28: return MacKey.returnKey
        case 0x29: return MacKey.escape
        case 0x2A: return MacKey.delete
        case 0x2B: return MacKey.tab
        case 0x2C: return MacKey.space
        case 0x2D: return MacKey.minus
        case 0x2E: return MacKey.equal
        case 0x2F: return MacKey.leftBracket
        case 0x30: return MacKey.rightBracket
        case 0x31, 0x32: return MacKey.backslash
        case 0x33: return MacKey.semicolon
        case 0x34: return MacKey.quote
        case 0x35: return MacKey.grave
        case 0x36: return MacKey.comma
        case 0x37: return MacKey.period
        case 0x38: return MacKey.slash
        case 0x39: return MacKey.capsLock
        case 0x3A...0x45: return fkeys[usage - 0x3A]
        case 0x4A: return MacKey.home
        case 0x4B: return MacKey.pageUp
        case 0x4C: return MacKey.forwardDelete
        case 0x4D: return MacKey.end
        case 0x4E: return MacKey.pageDown
        case 0x4F: return MacKey.right
        case 0x50: return MacKey.left
        case 0x51: return MacKey.down
        case 0x52: return MacKey.up
        case 0x58: return MacKey.returnKey // keypad enter
        case 0x64: return MacKey.isoSection
        case 0xE0: return MacKey.control
        case 0xE1: return MacKey.shift
        case 0xE2: return MacKey.option
        case 0xE3: return MacKey.command
        case 0xE4: return MacKey.rightControl
        case 0xE5: return MacKey.rightShift
        case 0xE6: return MacKey.rightOption
        case 0xE7: return MacKey.rightCommand
        default: return nil
        }
    }
}
