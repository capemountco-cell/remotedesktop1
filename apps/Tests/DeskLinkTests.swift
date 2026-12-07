import XCTest
import Network
import CryptoKit

/// End-to-end: a real host and client DeskLink over loopback TCP, pairing with a code, then a stored key.
final class DeskLinkTests: XCTestCase {
    final class TestAuth: HostAuthenticator {
        var code = "246810"
        var keys: [String: Data] = [:]
        var failures = 0
        func authKey(for hello: ClientHello, transcript: Data) -> Result<SymmetricKey, DeskError> {
            switch hello.mode {
            case .pair: return .success(Handshake.pairingKey(code: code, transcript: transcript))
            case .token:
                guard let k = keys[hello.deviceID] else { return .failure(.authFailed("unknown")) }
                return .success(SymmetricKey(data: k))
            }
        }
        func authenticationFailed(for hello: ClientHello) { failures += 1 }
        func authenticationSucceeded(for hello: ClientHello) {}
    }

    private var listener: NWListener!
    private var hostLinks: [DeskLink] = []
    private let auth = TestAuth()

    override func setUpWithError() throws {
        listener = try NWListener(using: DeskLink.tcpParameters(), on: .any)
        let ready = expectation(description: "listening")
        listener.stateUpdateHandler = { if case .ready = $0 { ready.fulfill() } }
        listener.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            let link = DeskLink(connection: conn)
            link.onEnvelope = { env in
                if case .control(.ping(let t)) = env { link.send(.pong(t: t)) }
                if case .control(.typeText(let s)) = env { link.send(.frame(VideoFrame(seq: 1, width: 2, height: 2, jpeg: Data(s.utf8)))) }
            }
            self.hostLinks.append(link)
            link.startHost(authenticator: self.auth)
        }
        listener.start(queue: .global())
        wait(for: [ready], timeout: 5)
    }

    override func tearDown() {
        listener.cancel()
        hostLinks.forEach { $0.close() }
    }

    private func client(_ credential: ClientCredential) -> DeskLink {
        let conn = NWConnection(host: "127.0.0.1", port: listener.port!, using: DeskLink.tcpParameters())
        let link = DeskLink(connection: conn)
        link.startClient(deviceID: "phone-1", deviceName: "Test iPhone", credential: credential)
        return link
    }

    func testPairPingAndFrame() {
        let secure = expectation(description: "secure")
        let pong = expectation(description: "pong")
        let frame = expectation(description: "frame")
        let c = client(.pairingCode("246 810"))
        c.onSecure = { sh, _ in
            XCTAssertEqual(sh?.hostName, HostIdentityName.current)
            secure.fulfill()
            c.send(.ping(t: 42))
            c.send(.typeText("pixels"))
        }
        c.onEnvelope = { env in
            switch env {
            case .control(.pong(let t)): XCTAssertEqual(t, 42); pong.fulfill()
            case .frame(let f): XCTAssertEqual(f.jpeg, Data("pixels".utf8)); frame.fulfill()
            default: break
            }
        }
        wait(for: [secure, pong, frame], timeout: 10)
        c.close()
    }

    func testWrongCodeIsRefused() {
        let closed = expectation(description: "refused")
        let c = client(.pairingCode("111111"))
        c.onSecure = { _, _ in XCTFail("should not connect") }
        c.onClose = { error in
            if case DeskError.authFailed? = error as? DeskError { closed.fulfill() }
            else { XCTFail("unexpected \(String(describing: error))") }
        }
        wait(for: [closed], timeout: 10)
        XCTAssertEqual(auth.failures, 1)
    }

    func testStoredDeviceKey() {
        let key = Handshake.randomBytes(32)
        auth.keys["phone-1"] = key
        let secure = expectation(description: "secure")
        let c = client(.deviceKey(key))
        c.onSecure = { _, _ in secure.fulfill() }
        wait(for: [secure], timeout: 10)
        c.close()
    }
}
