import SwiftUI
import Network

/// Pair a new Mac: scan its QR code, type its Desk ID + code, or enter an address (Tailscale/LAN).
struct AddMacView: View {
    let onPair: (SavedMac, String, NWEndpoint?) -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var discovery = Discovery.shared
    @State private var showScanner = false
    @State private var deskID = ""
    @State private var code = ""
    @State private var address = ""
    @State private var addressCode = ""
    @State private var resolving = false
    @State private var error: String?

    static func mac(from p: PairingPayload) -> (SavedMac, String) {
        let id = p.deskID.isEmpty ? UUID().uuidString : p.deskID
        return (SavedMac(id: id, name: p.name, deskID: p.deskID, addresses: p.addresses, port: p.port), p.code)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showScanner = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "qrcode.viewfinder").font(.system(size: 24)).foregroundStyle(DeskTheme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Scan the code on your Mac").font(.system(size: 17, weight: .semibold))
                                Text("Fastest — fills everything in").font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                            }
                        }
                        .frame(minHeight: 56)
                    }
                    .foregroundStyle(DeskTheme.textPrimary)
                }

                Section {
                    TextField("Desk ID (123 456 789)", text: $deskID)
                        .keyboardType(.numberPad)
                        .font(.system(size: 18, design: .monospaced))
                        .frame(minHeight: 44)
                    TextField("Pairing code", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.system(size: 18, design: .monospaced))
                        .frame(minHeight: 44)
                    Button {
                        Task { await pairByDeskID() }
                    } label: {
                        HStack {
                            Text("Pair by Desk ID").fontWeight(.semibold)
                            if resolving { Spacer(); ProgressView() }
                        }
                        .frame(minHeight: 44)
                    }
                    .disabled(!DeskID.isValid(deskID) || code.filter(\.isNumber).count != PairCode.length || resolving)
                } header: {
                    Text("Desk ID")
                } footer: {
                    if !deskID.isEmpty && DeskID.normalize(deskID).count == 9 && !DeskID.isValid(deskID) {
                        Text("That Desk ID doesn't look right. Check the number on your Mac.").foregroundStyle(DeskTheme.danger)
                    } else {
                        Text("Both numbers are shown in Desk on your Mac.")
                    }
                }

                Section {
                    TextField("192.168.1.20 or 100.x.y.z:52400", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .frame(minHeight: 44)
                    TextField("Pairing code", text: $addressCode)
                        .keyboardType(.numberPad)
                        .frame(minHeight: 44)
                    Button("Pair by address") { pairByAddress() }
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                        .disabled(HostAddress.parse(address) == nil || addressCode.filter(\.isNumber).count != PairCode.length)
                } header: {
                    Text("Address")
                } footer: {
                    Text("Use the Mac's Wi-Fi address, or its Tailscale address to connect from anywhere.")
                }

                if let error {
                    Section { Text(error).foregroundStyle(DeskTheme.danger) }
                }
            }
            .navigationTitle("Add a Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
            }
            .sheet(isPresented: $showScanner) {
                ZStack(alignment: .top) {
                    QRScannerView { s in
                        showScanner = false
                        guard let p = PairingPayload(string: s) else { return }
                        let (mac, code) = AddMacView.mac(from: p)
                        let endpoint = discovery.nearby.first { !p.deskID.isEmpty && $0.deskID == p.deskID }?.endpoint
                        onPair(mac, code, endpoint)
                    }
                    .ignoresSafeArea()
                    Text("Point at the QR code in Desk on your Mac")
                        .font(.system(size: 15, weight: .semibold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 24)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func pairByDeskID() async {
        error = nil
        resolving = true
        defer { resolving = false }
        let id = DeskID.normalize(deskID)
        let nearby = discovery.nearby.first { $0.deskID == id }
        do {
            let host = try await DeskAPI.shared.resolve(deskID: id)
            let mac = SavedMac(id: id, name: host.name, deskID: id, addresses: host.addresses, port: UInt16(host.port))
            onPair(mac, code.filter(\.isNumber), nearby?.endpoint)
        } catch {
            if let nearby {
                // Offline lookup failed but the Mac is right here on Wi-Fi.
                let mac = SavedMac(id: id, name: nearby.name, deskID: id, addresses: [], port: deskDefaultPort)
                onPair(mac, code.filter(\.isNumber), nearby.endpoint)
            } else {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func pairByAddress() {
        guard let hp = HostAddress.parse(address) else { return }
        let mac = SavedMac(id: UUID().uuidString, name: "Mac", deskID: "", addresses: [hp.host], port: hp.port)
        onPair(mac, addressCode.filter(\.isNumber), nil)
    }
}
