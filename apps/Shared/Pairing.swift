import Foundation

/// 9-digit Desk ID shown on the Mac ("123 456 789"). The last digit is a Luhn check digit so typos are caught on the phone.
public enum DeskID {
    public static func generate() -> String {
        var digits = (0..<8).map { _ in Int.random(in: 0...9) }
        if digits[0] == 0 { digits[0] = Int.random(in: 1...9) }
        digits.append(luhnCheckDigit(for: digits))
        return digits.map(String.init).joined()
    }

    public static func luhnCheckDigit(for digits: [Int]) -> Int {
        var sum = 0
        for (i, d) in digits.reversed().enumerated() {
            if i % 2 == 0 {
                let x = d * 2
                sum += x > 9 ? x - 9 : x
            } else {
                sum += d
            }
        }
        return (10 - sum % 10) % 10
    }

    public static func normalize(_ s: String) -> String { s.filter(\.isNumber) }

    public static func isValid(_ s: String) -> Bool {
        let n = normalize(s)
        guard n.count == 9 else { return false }
        let digits = n.compactMap { Int(String($0)) }
        return luhnCheckDigit(for: Array(digits.prefix(8))) == digits[8]
    }

    public static func format(_ s: String) -> String {
        let n = normalize(s)
        var out = ""
        for (i, c) in n.enumerated() {
            if i > 0 && i % 3 == 0 { out.append(" ") }
            out.append(c)
        }
        return out
    }
}

/// Short numeric code the Mac shows for first-time pairing.
public enum PairCode {
    public static let length = 6
    public static func generate() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }
    public static func format(_ code: String) -> String {
        let n = code.filter(\.isNumber)
        guard n.count == 6 else { return n }
        return String(n.prefix(3)) + " " + String(n.suffix(3))
    }
}

/// Locks pairing for a while after repeated wrong codes, so a 6-digit code can't be brute forced.
public struct AttemptLimiter {
    public let maxFailures: Int
    public let lockout: TimeInterval
    private(set) public var failures = 0
    private(set) public var lockedUntil: Date?

    public init(maxFailures: Int = 5, lockout: TimeInterval = 300) {
        self.maxFailures = maxFailures
        self.lockout = lockout
    }

    public func isLocked(now: Date = Date()) -> Bool {
        if let until = lockedUntil, now < until { return true }
        return false
    }

    /// Returns true when this failure triggered a lockout (the host should rotate its code).
    @discardableResult
    public mutating func recordFailure(now: Date = Date()) -> Bool {
        if let until = lockedUntil, now >= until { lockedUntil = nil; failures = 0 }
        failures += 1
        if failures >= maxFailures {
            lockedUntil = now.addingTimeInterval(lockout)
            failures = 0
            return true
        }
        return false
    }

    public mutating func recordSuccess() {
        failures = 0
        lockedUntil = nil
    }
}

/// Contents of the QR code the Mac shows: desk://pair?n=<name>&id=<deskid>&a=<addr,addr>&p=<port>&c=<code>
public struct PairingPayload: Equatable {
    public var name: String
    public var deskID: String
    public var addresses: [String]
    public var port: UInt16
    public var code: String

    public init(name: String, deskID: String, addresses: [String], port: UInt16, code: String) {
        self.name = name; self.deskID = deskID; self.addresses = addresses; self.port = port; self.code = code
    }

    public var url: URL {
        var c = URLComponents()
        c.scheme = "desk"
        c.host = "pair"
        c.queryItems = [
            URLQueryItem(name: "n", value: name),
            URLQueryItem(name: "id", value: deskID),
            URLQueryItem(name: "a", value: addresses.joined(separator: ",")),
            URLQueryItem(name: "p", value: String(port)),
            URLQueryItem(name: "c", value: code),
        ]
        return c.url!
    }

    public init?(string: String) {
        guard let c = URLComponents(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              c.scheme == "desk", c.host == "pair" else { return nil }
        var q: [String: String] = [:]
        for item in c.queryItems ?? [] { q[item.name] = item.value ?? "" }
        guard let code = q["c"], code.filter(\.isNumber).count == PairCode.length else { return nil }
        let addrs = (q["a"] ?? "").split(separator: ",").map(String.init).filter { !$0.isEmpty }
        let port = UInt16(q["p"] ?? "") ?? deskDefaultPort
        self.init(name: q["n"].flatMap { $0.isEmpty ? nil : $0 } ?? "Mac", deskID: q["id"] ?? "",
                  addresses: addrs, port: port, code: code.filter(\.isNumber))
    }
}

/// Parses "host", "host:port", "[v6]:port" typed by the user.
public enum HostAddress {
    public static func parse(_ raw: String, defaultPort: UInt16 = deskDefaultPort) -> (host: String, port: UInt16)? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains(" ") else { return nil }
        if s.hasPrefix("[") {
            guard let close = s.firstIndex(of: "]") else { return nil }
            let host = String(s[s.index(after: s.startIndex)..<close])
            let rest = s[s.index(after: close)...]
            if rest.isEmpty { return host.isEmpty ? nil : (host, defaultPort) }
            guard rest.hasPrefix(":"), let p = UInt16(rest.dropFirst()), p > 0 else { return nil }
            return (host, p)
        }
        let colonCount = s.filter { $0 == ":" }.count
        if colonCount == 1 {
            let parts = s.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, let p = UInt16(parts[1]), p > 0 else { return nil }
            return (String(parts[0]), p)
        }
        return (s, defaultPort) // hostname, IPv4, or bare IPv6
    }
}

/// Wake-on-LAN "magic packet": 6 x 0xFF followed by the MAC address 16 times.
public enum WakeOnLAN {
    public static func parseMAC(_ s: String) -> [UInt8]? {
        let parts = s.split(whereSeparator: { $0 == ":" || $0 == "-" })
        guard parts.count == 6 else { return nil }
        let bytes = parts.compactMap { UInt8($0, radix: 16) }
        return bytes.count == 6 ? bytes : nil
    }

    public static func magicPacket(mac: String) -> Data? {
        guard let m = parseMAC(mac) else { return nil }
        var d = Data(repeating: 0xff, count: 6)
        for _ in 0..<16 { d.append(contentsOf: m) }
        return d
    }
}
