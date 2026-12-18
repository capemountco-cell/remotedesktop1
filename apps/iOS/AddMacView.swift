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
    @State private var resolving = false
    @State private var error: String?

    static func mac(from p: PairingPayload) -> (SavedMac, String) {
        let id = p.deskID.isEmpty ? UUID().uuidString : p.deskID
        return (SavedMac(id: id, name: p.name, deskID: p.deskID, addresses: p.addresses, port: p.port), p.code)
    }

    private enum Field { case deskID, code, address }
    @FocusState private var focus: Field?
    @State private var useAddress = false

    private var codeOK: Bool { code.filter(\.isNumber).count == PairCode.length }
    private var canPair: Bool {
        guard codeOK, !resolving else { return false }
        return useAddress ? HostAddress.parse(address) != nil : DeskID.isValid(deskID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    DeskTitle("Add a Mac")
                        .padding(.top, 4)
                    VStack(spacing: 14) {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.system(size: 28, weight: .regular)).foregroundStyle(DeskTheme.textPrimary)
                            .frame(width: 60, height: 60)
                            .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                            .accessibilityHidden(true)
                        Text("Scan the code in Desk on your Mac. It fills everything in.")
                            .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
                        Button { showScanner = true } label: {
                            Label("Open the camera", systemImage: "camera.fill")
                        }
                        .buttonStyle(.desk(.primary))
                    }
                    .frame(maxWidth: .infinity)
                    .deskCard(padding: 20)

                    HStack {
                        Rectangle().fill(DeskTheme.hairline).frame(height: 1)
                        Text("or type the numbers").font(DeskType.label).foregroundStyle(DeskTheme.textTertiary).fixedSize()
                        Rectangle().fill(DeskTheme.hairline).frame(height: 1)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        if useAddress {
                            LabeledField(label: "Mac's address", hint: "192.168.1.20 or a Tailscale address") {
                                TextField("192.168.1.20", text: $address)
                                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                    .focused($focus, equals: .address)
                            }
                        } else {
                            LabeledField(label: "Desk ID", hint: deskIDHint, hintIsError: deskIDLooksWrong) {
                                TextField("123 456 789", text: $deskID)
                                    .keyboardType(.numberPad)
                                    .focused($focus, equals: .deskID)
                                    .onChange(of: deskID) { _, v in
                                        let f = DeskID.format(String(v.filter(\.isNumber).prefix(9)))
                                        if f != v { deskID = f }
                                        if DeskID.normalize(f).count == 9 { focus = .code }
                                    }
                            }
                        }
                        LabeledField(label: "Pairing code", hint: "The 6 digits next to it on your Mac.") {
                            TextField("000 000", text: $code)
                                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                                .focused($focus, equals: .code)
                                .onChange(of: code) { _, v in
                                    let f = PairCode.format(String(v.filter(\.isNumber).prefix(PairCode.length)))
                                    if f != v { code = f }
                                }
                        }
                        if let error {
                            Label(error, systemImage: "exclamationmark.circle.fill")
                                .font(.callout).foregroundStyle(DeskTheme.danger)
                        }
                        Button {
                            if useAddress { pairByAddress() } else { Task { await pairByDeskID() } }
                        } label: {
                            HStack(spacing: 8) {
                                if resolving { ProgressView().tint(.white) }
                                Text(resolving ? "Finding your Mac…" : "Connect")
                            }
                        }
                        .buttonStyle(.desk(.secondary))
                        .disabled(!canPair)
                        Button(useAddress ? "Use the Desk ID instead" : "Connect by address instead") {
                            withAnimation { useAddress.toggle(); error = nil }
                        }
                        .font(.callout).foregroundStyle(DeskTheme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DeskTheme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(DeskTheme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundStyle(DeskTheme.textPrimary)
                }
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
                    Text("Point at the square code in Desk on your Mac")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(DeskTheme.textPrimary)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(DeskTheme.panel.opacity(0.92), in: Capsule())
                        .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                        .padding(.top, 24)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var deskIDLooksWrong: Bool {
        DeskID.normalize(deskID).count == 9 && !DeskID.isValid(deskID)
    }

    private var deskIDHint: String {
        deskIDLooksWrong ? "That doesn't look right. Check the number on your Mac." : "9 digits, shown in Desk on your Mac."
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
        onPair(mac, code.filter(\.isNumber), nil)
    }
}

/// A big, labelled text field: the label above, a hint below. Easier to read than placeholder-only fields.
struct LabeledField<Content: View>: View {
    let label: String
    var hint: String? = nil
    var hintIsError = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(DeskType.label).foregroundStyle(DeskTheme.textTertiary)
            content()
                .font(.system(.title3, design: .monospaced, weight: .medium))
                .foregroundStyle(DeskTheme.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: 54)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            if let hint {
                Text(hint).font(.system(size: 13)).foregroundStyle(hintIsError ? DeskTheme.danger : DeskTheme.textSecondary)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
