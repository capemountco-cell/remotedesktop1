import Foundation
import CoreGraphics

/// Version of the Desk wire protocol. Bumped on breaking changes.
public let deskProtocolVersion = 1
/// Default TCP port the Mac host listens on.
public let deskDefaultPort: UInt16 = 52400
/// Bonjour service type advertised by the Mac host.
public let deskBonjourType = "_desk._tcp"

public enum MouseButton: String, Codable, Equatable {
    case left, right, middle
}

public struct KeyModifiers: OptionSet, Codable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let shift = KeyModifiers(rawValue: 1 << 0)
    public static let control = KeyModifiers(rawValue: 1 << 1)
    public static let option = KeyModifiers(rawValue: 1 << 2)
    public static let command = KeyModifiers(rawValue: 1 << 3)
    public static let function = KeyModifiers(rawValue: 1 << 4)
    public static let capsLock = KeyModifiers(rawValue: 1 << 5)
}

public enum PowerAction: String, Codable, Equatable, CaseIterable {
    case sleep, lock, displayOff, wakeDisplay
}

/// Hardware media / system keys (sent as NX system-defined events on the Mac).
public enum MediaKey: String, Codable, Equatable, CaseIterable {
    case brightnessDown, brightnessUp, volumeDown, volumeUp, mute, previous, playPause, next
    case missionControl, launchpad
}

public struct StreamSettings: Codable, Equatable {
    /// JPEG quality 0.2 ... 0.95
    public var quality: Double
    /// Longest edge of the streamed image, in pixels.
    public var maxDimension: Int
    /// Target frames per second.
    public var fps: Int
    public init(quality: Double = 0.55, maxDimension: Int = 1600, fps: Int = 30) {
        self.quality = quality
        self.maxDimension = maxDimension
        self.fps = fps
    }
    /// Clamped to safe ranges so a bad client can't overload the Mac.
    public var clamped: StreamSettings {
        StreamSettings(quality: min(max(quality, 0.2), 0.95),
                       maxDimension: min(max(maxDimension, 480), 3840),
                       fps: min(max(fps, 5), 60))
    }
    public static let presets: [(name: String, settings: StreamSettings)] = [
        ("Data saver", StreamSettings(quality: 0.4, maxDimension: 1100, fps: 15)),
        ("Balanced", StreamSettings(quality: 0.55, maxDimension: 1600, fps: 30)),
        ("Sharp", StreamSettings(quality: 0.75, maxDimension: 2400, fps: 30)),
    ]
}

public struct DisplayInfo: Codable, Equatable, Identifiable, Hashable {
    public var id: UInt32
    public var name: String
    public var width: Int
    public var height: Int
    public var isVirtual: Bool
    public init(id: UInt32, name: String, width: Int, height: Int, isVirtual: Bool = false) {
        self.id = id; self.name = name; self.width = width; self.height = height; self.isVirtual = isVirtual
    }
}

public struct RunningApp: Codable, Equatable, Identifiable, Hashable {
    public var id: String { bundleID }
    public var name: String
    public var bundleID: String
    public var iconPNG: Data?
    public var isActive: Bool
    public init(name: String, bundleID: String, iconPNG: Data?, isActive: Bool) {
        self.name = name; self.bundleID = bundleID; self.iconPNG = iconPNG; self.isActive = isActive
    }
}

/// Keeps the iPhone's app dock steady: an app that just opened goes to the left end,
/// apps already shown keep their place, and closed apps drop out.
public enum AppDockOrder {
    public static func merge(previous: [String], current: [String]) -> [String] {
        var seen = Set<String>()
        let now = current.filter { seen.insert($0).inserted }
        let kept = previous.filter { seen.contains($0) }
        let fresh = now.filter { !kept.contains($0) }
        return fresh + kept
    }
}

public struct Welcome: Codable, Equatable {
    public var hostName: String
    public var deskID: String
    public var macModel: String
    public var osVersion: String
    public var appVersion: String
    /// Long-term key issued to the device on first pairing (nil on token logins).
    public var deviceKey: Data?
    public var displays: [DisplayInfo]
    public var activeDisplayID: UInt32
    /// Hardware address of the Mac's primary interface, for Wake-on-LAN.
    public var macAddress: String?
    public var aiCommandsAllowed: Bool
    public var streamSettings: StreamSettings
    public init(hostName: String, deskID: String, macModel: String, osVersion: String, appVersion: String,
                deviceKey: Data?, displays: [DisplayInfo], activeDisplayID: UInt32, macAddress: String?,
                aiCommandsAllowed: Bool, streamSettings: StreamSettings) {
        self.hostName = hostName; self.deskID = deskID; self.macModel = macModel; self.osVersion = osVersion
        self.appVersion = appVersion; self.deviceKey = deviceKey; self.displays = displays
        self.activeDisplayID = activeDisplayID; self.macAddress = macAddress
        self.aiCommandsAllowed = aiCommandsAllowed; self.streamSettings = streamSettings
    }
}

/// What's in front on the Mac, so voice can tell "type this" from "do this".
public struct FocusInfo: Codable, Equatable {
    public var appName: String
    public var bundleID: String
    public var windowTitle: String
    /// True when the focused element takes text (a text field, text area or editable web area).
    public var textField: Bool
    public var runningApps: [String]
    public var installedApps: [String]
    /// Where the focused text field is on the streamed display, 0...1 from the top left. nil when unknown.
    public var textFrame: FocusRect?
    /// Where the text cursor is, same units. nil when the app doesn't say.
    public var caret: FocusRect?
    public init(appName: String, bundleID: String, windowTitle: String, textField: Bool,
                runningApps: [String], installedApps: [String], textFrame: FocusRect? = nil, caret: FocusRect? = nil) {
        self.appName = appName; self.bundleID = bundleID; self.windowTitle = windowTitle
        self.textField = textField; self.runningApps = runningApps; self.installedApps = installedApps
        self.textFrame = textFrame; self.caret = caret
    }
}

/// A rectangle on the streamed display, 0...1 from the top left.
public struct FocusRect: Codable, Equatable {
    public var x: Double, y: Double, w: Double, h: Double
    public init(x: Double, y: Double, w: Double, h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    public var cgRect: CGRect { CGRect(x: x, y: y, width: w, height: h) }

    /// A rectangle in display points made relative to `display`, clipped to it. nil when it's off the display or empty.
    public static func normalized(_ r: CGRect, in display: CGRect) -> FocusRect? {
        guard display.width > 0, display.height > 0, r.width > 0 || r.height > 0 else { return nil }
        let clipped = r.insetBy(dx: r.width == 0 ? -0.5 : 0, dy: r.height == 0 ? -0.5 : 0).intersection(display)
        guard !clipped.isNull, clipped.width > 0, clipped.height > 0 else { return nil }
        return FocusRect(x: Double((clipped.minX - display.minX) / display.width),
                         y: Double((clipped.minY - display.minY) / display.height),
                         w: Double(clipped.width / display.width), h: Double(clipped.height / display.height))
    }
}

/// Things voice can ask the Mac to do beyond keys and typing.
public enum MacAction: Codable, Equatable {
    /// Open (or bring to the front) an app by its name, e.g. "Claude", "System Settings".
    case openApp(String)
    case quitApp(String)
    /// Only http(s) links.
    case openURL(String)

    public var label: String {
        switch self {
        case .openApp(let n): return "Open \(n)"
        case .quitApp(let n): return "Quit \(n)"
        case .openURL(let u): return "Open \(u)"
        }
    }
}

/// Every encrypted control message exchanged after the handshake.
public enum ControlMessage: Codable, Equatable {
    // Host -> client
    case welcome(Welcome)
    case displays([DisplayInfo], active: UInt32)
    case apps([RunningApp])
    case systemInfo(String)
    case commandOutput(id: String, output: String, exitCode: Int32, durationMs: Int)
    case commandRejected(id: String, reason: String)
    case clipboard(String)
    case notice(String)
    case pong(t: Double)
    case focus(FocusInfo)
    case actionDone(id: String, ok: Bool, detail: String)

    // Client -> host
    case frameAck(seq: UInt32)
    case mouseMove(dx: Double, dy: Double)
    case mouseMoveTo(x: Double, y: Double)
    case mouseButton(MouseButton, down: Bool)
    case click(MouseButton, count: Int)
    case scroll(dx: Double, dy: Double)
    case key(code: UInt16, down: Bool, modifiers: KeyModifiers)
    case keyTap(code: UInt16, modifiers: KeyModifiers)
    case media(MediaKey)
    case typeText(String)
    case setStreamSettings(StreamSettings)
    case selectDisplay(id: UInt32)
    /// Ask the Mac to add (or remove) a virtual display sized for the phone, in pixels.
    case virtualDisplay(enabled: Bool, width: Int, height: Int)
    case power(PowerAction)
    case launchApp(bundleID: String)
    case appsRequest
    case systemInfoRequest
    case runCommand(id: String, command: String, admin: Bool)
    case clipboardSet(String)
    case clipboardRequest
    case ping(t: Double)
    case focusRequest
    case perform(id: String, action: MacAction)
    case bye
}

/// Wire envelope after decryption: first byte is the kind.
public enum Envelope: Equatable {
    case control(ControlMessage)
    case frame(VideoFrame)

    static let controlKind: UInt8 = 1
    static let frameKind: UInt8 = 2

    public func encode() throws -> Data {
        switch self {
        case .control(let m):
            var d = Data([Envelope.controlKind])
            d.append(try JSONEncoder().encode(m))
            return d
        case .frame(let f):
            var d = Data([Envelope.frameKind])
            d.append(f.encode())
            return d
        }
    }

    public static func decode(_ data: Data) throws -> Envelope {
        guard let kind = data.first else { throw DeskError.malformed("empty envelope") }
        let body = data.dropFirst()
        switch kind {
        case controlKind:
            return .control(try JSONDecoder().decode(ControlMessage.self, from: Data(body)))
        case frameKind:
            return .frame(try VideoFrame.decode(Data(body)))
        default:
            throw DeskError.malformed("unknown envelope kind \(kind)")
        }
    }
}

/// One JPEG-compressed screen image.
public struct VideoFrame: Equatable {
    public var seq: UInt32
    public var width: UInt16
    public var height: UInt16
    public var jpeg: Data
    public init(seq: UInt32, width: UInt16, height: UInt16, jpeg: Data) {
        self.seq = seq; self.width = width; self.height = height; self.jpeg = jpeg
    }

    public func encode() -> Data {
        var d = Data(capacity: 8 + jpeg.count)
        d.appendBE(seq)
        d.appendBE(width)
        d.appendBE(height)
        d.append(jpeg)
        return d
    }

    public static func decode(_ data: Data) throws -> VideoFrame {
        guard data.count >= 8 else { throw DeskError.malformed("short frame") }
        let b = [UInt8](data.prefix(8))
        let seq = UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3])
        let w = UInt16(b[4]) << 8 | UInt16(b[5])
        let h = UInt16(b[6]) << 8 | UInt16(b[7])
        return VideoFrame(seq: seq, width: w, height: h, jpeg: Data(data.dropFirst(8)))
    }
}

public enum DeskError: Error, Equatable, LocalizedError {
    case malformed(String)
    case authFailed(String)
    case decryptFailed
    case closed
    case timeout

    public var errorDescription: String? {
        switch self {
        case .malformed(let s): return "Unexpected data from the other device (\(s))."
        case .authFailed(let s): return s
        case .decryptFailed: return "The secure connection was interrupted."
        case .closed: return "The connection closed."
        case .timeout: return "The Mac didn't answer in time."
        }
    }
}

extension Data {
    mutating func appendBE(_ v: UInt32) {
        append(contentsOf: [UInt8(v >> 24 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)])
    }
    mutating func appendBE(_ v: UInt16) {
        append(contentsOf: [UInt8(v >> 8 & 0xff), UInt8(v & 0xff)])
    }
    mutating func appendBE(_ v: UInt64) {
        for shift in stride(from: 56, through: 0, by: -8) { append(UInt8(v >> UInt64(shift) & 0xff)) }
    }
}
