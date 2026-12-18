import Foundation
import Network

/// A Mac running Desk found on the local network via Bonjour.
struct NearbyMac: Identifiable, Equatable {
    var id: String { deskID.isEmpty ? name : deskID }
    let name: String
    let deskID: String
    let endpoint: NWEndpoint
}

final class Discovery: ObservableObject {
    static let shared = Discovery()
    @Published private(set) var nearby: [NearbyMac] = []
    @Published private(set) var permissionDenied = false
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: deskBonjourType, domain: nil), using: params)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let macs: [NearbyMac] = results.compactMap { r in
                guard case let .service(name, _, _, _) = r.endpoint else { return nil }
                var deskID = ""
                if case let .bonjour(txt) = r.metadata { deskID = txt["id"] ?? "" }
                return NearbyMac(name: name, deskID: deskID, endpoint: r.endpoint)
            }
            DispatchQueue.main.async { self?.nearby = macs.sorted { $0.name < $1.name } }
        }
        b.stateUpdateHandler = { [weak self] state in
            DispatchQueue.main.async {
                switch state {
                case .failed, .waiting:
                    self?.permissionDenied = true
                case .ready:
                    self?.permissionDenied = false
                default: break
                }
            }
        }
        browser = b
        b.start(queue: DispatchQueue(label: "desk.discovery"))
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }

    func nearby(for mac: SavedMac) -> NearbyMac? {
        nearby.first { !mac.deskID.isEmpty && $0.deskID == mac.deskID }
    }
}
