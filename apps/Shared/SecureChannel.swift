import Foundation
import CryptoKit

/// Splits a TCP byte stream into length-prefixed frames (UInt32 big-endian length + body).
public struct FrameBuffer {
    public static let maxFrame = 16 * 1024 * 1024
    private var buffer = Data()
    public init() {}

    public static func wrap(_ body: Data) -> Data {
        var d = Data(capacity: body.count + 4)
        d.appendBE(UInt32(body.count))
        d.append(body)
        return d
    }

    public mutating func append(_ data: Data) { buffer.append(data) }

    /// Returns the next complete frame, or nil if more bytes are needed.
    public mutating func next() throws -> Data? {
        guard buffer.count >= 4 else { return nil }
        let start = buffer.startIndex
        let len = Int(buffer[start]) << 24 | Int(buffer[start + 1]) << 16 | Int(buffer[start + 2]) << 8 | Int(buffer[start + 3])
        guard len <= FrameBuffer.maxFrame else { throw DeskError.malformed("frame too large (\(len))") }
        guard buffer.count >= 4 + len else { return nil }
        let body = buffer.subdata(in: (start + 4)..<(start + 4 + len))
        buffer.removeSubrange(start..<(start + 4 + len))
        if buffer.isEmpty { buffer = Data() } // reset indices
        return body
    }

    public var pendingBytes: Int { buffer.count }
}

/// ChaCha20-Poly1305 with an implicit, strictly increasing per-direction counter as the nonce.
/// TCP keeps order, so both sides always agree on the counter; replays and reorders fail to open.
public struct SecureBox {
    private let key: SymmetricKey
    private var counter: UInt64 = 0
    public init(key: SymmetricKey) { self.key = key }

    private func nonce(_ n: UInt64) throws -> ChaChaPoly.Nonce {
        var bytes = Data([0, 0, 0, 0])
        bytes.appendBE(n)
        return try ChaChaPoly.Nonce(data: bytes)
    }

    public mutating func seal(_ plaintext: Data) throws -> Data {
        let box = try ChaChaPoly.seal(plaintext, using: key, nonce: try nonce(counter))
        counter += 1
        return Data(box.ciphertext) + Data(box.tag) // fresh, zero-based buffer
    }

    public mutating func open(_ sealed: Data) throws -> Data {
        guard sealed.count >= 16 else { throw DeskError.decryptFailed }
        let ct = sealed.prefix(sealed.count - 16)
        let tag = sealed.suffix(16)
        do {
            let box = try ChaChaPoly.SealedBox(nonce: try nonce(counter), ciphertext: ct, tag: tag)
            let plain = try ChaChaPoly.open(box, using: key)
            counter += 1
            return plain
        } catch {
            throw DeskError.decryptFailed
        }
    }
}

// MARK: - Handshake

/// Plaintext handshake messages (JSON), exchanged before encryption starts.
public struct ClientHello: Codable, Equatable {
    public enum Mode: String, Codable { case pair, token }
    public var v: Int
    public var mode: Mode
    public var publicKey: Data
    public var nonce: Data
    public var deviceID: String
    public var deviceName: String
    public init(v: Int = deskProtocolVersion, mode: Mode, publicKey: Data, nonce: Data, deviceID: String, deviceName: String) {
        self.v = v; self.mode = mode; self.publicKey = publicKey; self.nonce = nonce
        self.deviceID = deviceID; self.deviceName = deviceName
    }
}

public struct ServerHello: Codable, Equatable {
    public var v: Int
    public var publicKey: Data
    public var nonce: Data
    public var hostName: String
    public var deskID: String
    public init(v: Int = deskProtocolVersion, publicKey: Data, nonce: Data, hostName: String, deskID: String) {
        self.v = v; self.publicKey = publicKey; self.nonce = nonce; self.hostName = hostName; self.deskID = deskID
    }
}

public struct AuthProof: Codable, Equatable {
    public var mac: Data
    /// Set by the host when it refuses the client (mac is empty then).
    public var error: String?
    public init(mac: Data, error: String? = nil) { self.mac = mac; self.error = error }
}

/// Pure functions behind the Desk handshake:
///  1. both sides exchange ephemeral X25519 keys + nonces (transcript),
///  2. each proves knowledge of a shared auth key (pairing code or stored device key) with an HMAC over the transcript,
///  3. session keys come from HKDF over (ECDH secret || auth key), so a man in the middle without the code learns nothing
///     and can't forge the proofs.
public enum Handshake {
    public static func randomBytes(_ n: Int) -> Data {
        var g = SystemRandomNumberGenerator()
        return Data((0..<n).map { _ in UInt8.random(in: 0...255, using: &g) })
    }

    public static func transcript(client: ClientHello, server: ServerHello) -> Data {
        var h = SHA256()
        h.update(data: Data("desk-v\(deskProtocolVersion)".utf8))
        h.update(data: Data(client.mode.rawValue.utf8))
        h.update(data: client.publicKey)
        h.update(data: server.publicKey)
        h.update(data: client.nonce)
        h.update(data: server.nonce)
        h.update(data: Data(client.deviceID.utf8))
        h.update(data: Data(server.deskID.utf8))
        return Data(h.finalize())
    }

    /// Auth key used while pairing with the short code shown on the Mac.
    public static func pairingKey(code: String, transcript: Data) -> SymmetricKey {
        let normalized = code.filter(\.isNumber)
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: Data(normalized.utf8)),
                                      salt: transcript, info: Data("desk-pair".utf8), outputByteCount: 32)
    }

    public static func proof(authKey: SymmetricKey, transcript: Data, role: String) -> Data {
        var msg = transcript
        msg.append(Data(role.utf8))
        return Data(HMAC<SHA256>.authenticationCode(for: msg, using: authKey))
    }

    public static func verify(proof: Data, authKey: SymmetricKey, transcript: Data, role: String) -> Bool {
        var msg = transcript
        msg.append(Data(role.utf8))
        return HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: msg, using: authKey)
    }

    public struct SessionKeys {
        public let clientToServer: SymmetricKey
        public let serverToClient: SymmetricKey
    }

    public static func sessionKeys(shared: SharedSecret, authKey: SymmetricKey, transcript: Data) -> SessionKeys {
        var ikm = shared.withUnsafeBytes { Data($0) }
        ikm.append(authKey.withUnsafeBytes { Data($0) })
        let okm = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: ikm), salt: transcript,
                                         info: Data("desk-session".utf8), outputByteCount: 64)
        let bytes = okm.withUnsafeBytes { Data($0) }
        return SessionKeys(clientToServer: SymmetricKey(data: bytes.prefix(32)),
                           serverToClient: SymmetricKey(data: bytes.suffix(32)))
    }
}
