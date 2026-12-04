import Foundation
import Network
import CryptoKit

/// How a client proves who it is.
public enum ClientCredential {
    case pairingCode(String)
    case deviceKey(Data)
}

/// Implemented by the Mac host to decide whether a client may connect.
public protocol HostAuthenticator: AnyObject {
    /// Return the auth key for this client, or a human readable refusal.
    func authKey(for hello: ClientHello, transcript: Data) -> Result<SymmetricKey, DeskError>
    func authenticationFailed(for hello: ClientHello)
    func authenticationSucceeded(for hello: ClientHello)
}

/// One encrypted Desk connection over TCP (Network.framework). Used by both the iPhone (client) and the Mac (host).
public final class DeskLink {
    public enum State: Equatable { case idle, handshaking, secure, closed }

    public let connection: NWConnection
    public let queue: DispatchQueue
    public private(set) var state: State = .idle

    /// Called on `queue` once the channel is encrypted. Clients get the host's hello; hosts get the client's.
    public var onSecure: ((ServerHello?, ClientHello?) -> Void)?
    public var onEnvelope: ((Envelope) -> Void)?
    public var onClose: ((Error?) -> Void)?

    private var frames = FrameBuffer()
    private var sendBox: SecureBox?
    private var recvBox: SecureBox?
    private var isClient = false
    private var credential: ClientCredential?
    private weak var authenticator: HostAuthenticator?
    private var privateKey = Curve25519.KeyAgreement.PrivateKey()
    private var clientHello: ClientHello?
    private var serverHello: ServerHello?
    private var transcript = Data()
    private var authKey: SymmetricKey?
    private var handshakeTimer: DispatchWorkItem?
    private var closeReported = false

    public init(connection: NWConnection, queue: DispatchQueue = DispatchQueue(label: "desk.link")) {
        self.connection = connection
        self.queue = queue
    }

    public static func tcpParameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.connectionTimeout = 8
        let p = NWParameters(tls: nil, tcp: tcp)
        p.includePeerToPeer = true
        p.serviceClass = .interactiveVideo
        return p
    }

    // MARK: Start

    public func startClient(deviceID: String, deviceName: String, credential: ClientCredential) {
        isClient = true
        self.credential = credential
        let mode: ClientHello.Mode
        if case .pairingCode = credential { mode = .pair } else { mode = .token }
        let hello = ClientHello(mode: mode, publicKey: privateKey.publicKey.rawRepresentation,
                                nonce: Handshake.randomBytes(32), deviceID: deviceID, deviceName: deviceName)
        clientHello = hello
        start { [weak self] in self?.sendPlain(hello) }
    }

    public func startHost(authenticator: HostAuthenticator) {
        isClient = false
        self.authenticator = authenticator
        start {}
    }

    private func start(onReady: @escaping () -> Void) {
        state = .handshaking
        connection.stateUpdateHandler = { [weak self] st in
            guard let self else { return }
            switch st {
            case .ready:
                onReady()
                self.receive()
            case .failed(let e):
                self.finish(e)
            case .waiting(let e):
                // No route yet (e.g. Mac offline). Treat as failure so the UI can report it.
                if self.isClient { self.finish(e) }
            case .cancelled:
                self.finish(nil)
            default: break
            }
        }
        let timer = DispatchWorkItem { [weak self] in
            guard let self, self.state == .handshaking else { return }
            self.finish(DeskError.timeout)
        }
        handshakeTimer = timer
        queue.asyncAfter(deadline: .now() + 12, execute: timer)
        connection.start(queue: queue)
    }

    // MARK: Send

    public func send(_ message: ControlMessage) { send(.control(message)) }

    public func send(_ envelope: Envelope, completion: (() -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self, self.state == .secure, var box = self.sendBox else { return }
            do {
                let sealed = try box.seal(try envelope.encode())
                self.sendBox = box
                self.connection.send(content: FrameBuffer.wrap(sealed), completion: .contentProcessed { _ in completion?() })
            } catch {
                self.finish(error)
            }
        }
    }

    private func sendPlain<T: Encodable>(_ value: T) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        connection.send(content: FrameBuffer.wrap(data), completion: .contentProcessed { _ in })
    }

    public func close() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.state == .secure {
                // Best effort goodbye, then cancel once it is flushed.
                if var box = self.sendBox, let data = try? box.seal(try Envelope.control(.bye).encode()) {
                    self.sendBox = box
                    self.connection.send(content: FrameBuffer.wrap(data), completion: .contentProcessed { [weak self] _ in
                        self?.connection.cancel()
                    })
                    self.state = .closed
                    return
                }
            }
            self.connection.cancel()
        }
    }

    // MARK: Receive

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.frames.append(data)
                do {
                    while let frame = try self.frames.next() {
                        try self.handle(frame)
                        if self.state == .closed { return }
                    }
                } catch {
                    self.finish(error)
                    return
                }
            }
            if let error { self.finish(error); return }
            if isComplete { self.finish(DeskError.closed); return }
            self.receive()
        }
    }

    private func handle(_ frame: Data) throws {
        if state == .secure {
            guard var box = recvBox else { throw DeskError.decryptFailed }
            let plain = try box.open(frame)
            recvBox = box
            let env = try Envelope.decode(plain)
            if case .control(.bye) = env { finish(DeskError.closed); return }
            onEnvelope?(env)
            return
        }
        let decoder = JSONDecoder()
        if isClient {
            if serverHello == nil {
                let sh = try decoder.decode(ServerHello.self, from: frame)
                try clientGotServerHello(sh)
            } else {
                let proof = try decoder.decode(AuthProof.self, from: frame)
                try clientGotProof(proof)
            }
        } else {
            if clientHello == nil {
                let ch = try decoder.decode(ClientHello.self, from: frame)
                try hostGotClientHello(ch)
            } else {
                let proof = try decoder.decode(AuthProof.self, from: frame)
                try hostGotProof(proof)
            }
        }
    }

    // MARK: Client handshake

    private func clientGotServerHello(_ sh: ServerHello) throws {
        guard sh.v == deskProtocolVersion else {
            throw DeskError.authFailed("This Mac runs a different version of Desk. Update both apps.")
        }
        guard let ch = clientHello, let credential else { throw DeskError.malformed("no hello") }
        serverHello = sh
        transcript = Handshake.transcript(client: ch, server: sh)
        let key: SymmetricKey
        switch credential {
        case .pairingCode(let code): key = Handshake.pairingKey(code: code, transcript: transcript)
        case .deviceKey(let k): key = SymmetricKey(data: k)
        }
        authKey = key
        sendPlain(AuthProof(mac: Handshake.proof(authKey: key, transcript: transcript, role: "client")))
    }

    private func clientGotProof(_ proof: AuthProof) throws {
        if let err = proof.error { throw DeskError.authFailed(err) }
        guard let key = authKey, let sh = serverHello else { throw DeskError.malformed("proof before hello") }
        guard Handshake.verify(proof: proof.mac, authKey: key, transcript: transcript, role: "server") else {
            throw DeskError.authFailed("The Mac couldn't prove its identity. Check the pairing code.")
        }
        let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: sh.publicKey)
        let shared = try privateKey.sharedSecretFromKeyAgreement(with: peer)
        let keys = Handshake.sessionKeys(shared: shared, authKey: key, transcript: transcript)
        sendBox = SecureBox(key: keys.clientToServer)
        recvBox = SecureBox(key: keys.serverToClient)
        becomeSecure()
        onSecure?(sh, nil)
    }

    // MARK: Host handshake

    private func hostGotClientHello(_ ch: ClientHello) throws {
        clientHello = ch
        let sh = ServerHello(publicKey: privateKey.publicKey.rawRepresentation, nonce: Handshake.randomBytes(32),
                             hostName: HostIdentityName.current, deskID: HostIdentityName.deskID)
        serverHello = sh
        transcript = Handshake.transcript(client: ch, server: sh)
        sendPlain(sh)
        if ch.v != deskProtocolVersion {
            sendPlain(AuthProof(mac: Data(), error: "Update Desk on your iPhone and Mac to the same version."))
            state = .closed
            queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.connection.cancel() }
        }
    }

    private func hostGotProof(_ proof: AuthProof) throws {
        guard let ch = clientHello, let sh = serverHello, let auth = authenticator else { throw DeskError.malformed("state") }
        switch auth.authKey(for: ch, transcript: transcript) {
        case .failure(let e):
            refuse(e.errorDescription ?? "Not allowed")
        case .success(let key):
            guard Handshake.verify(proof: proof.mac, authKey: key, transcript: transcript, role: "client") else {
                auth.authenticationFailed(for: ch)
                refuse(ch.mode == .pair ? "Wrong pairing code. Check the code shown in Desk on your Mac."
                                        : "This iPhone is no longer trusted by the Mac. Pair it again.")
                return
            }
            sendPlain(AuthProof(mac: Handshake.proof(authKey: key, transcript: transcript, role: "server")))
            let peer = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: ch.publicKey)
            let shared = try privateKey.sharedSecretFromKeyAgreement(with: peer)
            let keys = Handshake.sessionKeys(shared: shared, authKey: key, transcript: transcript)
            sendBox = SecureBox(key: keys.serverToClient)
            recvBox = SecureBox(key: keys.clientToServer)
            auth.authenticationSucceeded(for: ch)
            becomeSecure()
            onSecure?(nil, ch)
            _ = sh
        }
    }

    private func refuse(_ reason: String) {
        sendPlain(AuthProof(mac: Data(), error: reason))
        state = .closed
        queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.connection.cancel() }
        report(DeskError.authFailed(reason))
    }

    private func becomeSecure() {
        state = .secure
        handshakeTimer?.cancel()
    }

    private func finish(_ error: Error?) {
        handshakeTimer?.cancel()
        let wasClosed = state == .closed
        state = .closed
        connection.stateUpdateHandler = nil
        connection.cancel()
        if !wasClosed || !closeReported { report(error) }
    }

    private func report(_ error: Error?) {
        guard !closeReported else { return }
        closeReported = true
        let cb = onClose
        onClose = nil
        cb?(error)
    }
}

/// The host fills these in at launch so the handshake can name the Mac. Unused on iOS.
public enum HostIdentityName {
    public static var current = "Mac"
    public static var deskID = ""
}
