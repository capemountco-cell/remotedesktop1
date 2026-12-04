import SwiftUI
import Network

extension SessionController: Identifiable {}

/// "Your Macs": saved Macs, Macs found nearby, and the way in to pair a new one.
struct HomeView: View {
    @ObservedObject private var store = MacStore.shared
    @ObservedObject private var discovery = Discovery.shared
    @State private var session: SessionController?
    @State private var showAdd = false
    @State private var pairTarget: NearbyMac?
    @State private var renaming: SavedMac?
    @State private var renameText = ""
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if store.macs.isEmpty {
                        OnboardingCards(onAdd: { showAdd = true })
                    } else {
                        ForEach(store.macs) { mac in
                            MacCard(mac: mac, nearby: discovery.nearby(for: mac) != nil,
                                    onConnect: { open(mac) },
                                    onWake: { toast = SessionController.wake(mac) },
                                    onRename: { renaming = mac; renameText = mac.name },
                                    onForget: { store.remove(mac) })
                        }
                    }
                    let unpaired = discovery.nearby.filter { n in !store.macs.contains { $0.deskID == n.deskID && !n.deskID.isEmpty } }
                    if !unpaired.isEmpty {
                        Text("Found on this Wi-Fi")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(DeskTheme.textSecondary)
                            .padding(.top, 6)
                        ForEach(unpaired) { n in
                            Button { pairTarget = n } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: "desktopcomputer").font(.system(size: 22)).foregroundStyle(DeskTheme.accent)
                                        .frame(width: 44, height: 44)
                                        .background(DeskTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(n.name).font(.system(size: 17, weight: .semibold))
                                        Text("Tap to pair").font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(DeskTheme.textTertiary)
                                }
                                .deskCard(padding: 14)
                            }
                            .foregroundStyle(DeskTheme.textPrimary)
                        }
                    }
                }
                .padding(16)
            }
            .background(DeskTheme.background.ignoresSafeArea())
            .navigationTitle("Your Macs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Add a Mac")
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.system(size: 14, weight: .medium)).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(20)
                        .onTapGesture { self.toast = nil }
                        .task { try? await Task.sleep(for: .seconds(4)); self.toast = nil }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { discovery.start() }
        .sheet(isPresented: $showAdd) {
            AddMacView { mac, code, endpoint in
                showAdd = false
                startPairing(mac: mac, code: code, endpoint: endpoint)
            }
        }
        .sheet(item: $pairTarget) { n in
            PairCodeSheet(name: n.name) { code in
                pairTarget = nil
                let mac = SavedMac(id: n.deskID.isEmpty ? UUID().uuidString : n.deskID, name: n.name, deskID: n.deskID,
                                   addresses: [], port: deskDefaultPort)
                startPairing(mac: mac, code: code, endpoint: n.endpoint)
            }
            .presentationDetents([.medium])
        }
        .alert("Rename Mac", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Save") { if let m = renaming { store.rename(m, to: renameText) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .fullScreenCover(item: $session) { s in
            SessionView(session: s) { session = nil }
        }
        .onOpenURL { url in
            // desk://pair links (e.g. scanned with the Camera app)
            guard let p = PairingPayload(string: url.absoluteString) else { return }
            let (mac, code) = AddMacView.mac(from: p)
            startPairing(mac: mac, code: code, endpoint: nil)
        }
    }

    private func open(_ mac: SavedMac) {
        let s = SessionController(mac: mac)
        session = s
        s.connect()
    }

    private func startPairing(mac: SavedMac, code: String, endpoint: NWEndpoint?) {
        let s = SessionController(mac: mac)
        session = s
        s.connect(pairingCode: code, preferred: endpoint)
    }
}

struct MacCard: View {
    let mac: SavedMac
    let nearby: Bool
    let onConnect: () -> Void
    let onWake: () -> Void
    let onRename: () -> Void
    let onForget: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: mac.symbol).font(.system(size: 26)).foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(LinearGradient(colors: [DeskTheme.panelRaised, DeskTheme.key], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(mac.name).font(.system(size: 19, weight: .semibold))
                    HStack(spacing: 6) {
                        Circle().fill(nearby ? DeskTheme.success : DeskTheme.textTertiary).frame(width: 7, height: 7)
                        Text(statusText).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                    }
                }
                Spacer()
                Menu {
                    Button { onWake() } label: { Label("Wake Mac", systemImage: "power") }
                    Button { onRename() } label: { Label("Rename", systemImage: "pencil") }
                    Button(role: .destructive) { onForget() } label: { Label("Forget this Mac", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(DeskTheme.textSecondary)
                }
                .accessibilityLabel("More for \(mac.name)")
            }
            Button(action: onConnect) {
                Text("Connect").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(DeskTheme.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .deskCard()
    }

    private var statusText: String {
        if nearby { return "On this Wi-Fi" }
        if let d = mac.lastConnected { return "Last used \(d.formatted(.relative(presentation: .named)))" }
        return "Paired"
    }
}

/// First-run explainer, styled after the reference site's step cards.
struct OnboardingCards: View {
    let onAdd: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Mac, in your hands.").font(.system(size: 30, weight: .bold))
                Text("Control your Mac from your iPhone like you're sitting at it — and get an AI IT partner when something breaks.")
                    .font(.system(size: 16)).foregroundStyle(DeskTheme.textSecondary)
            }
            .padding(.bottom, 4)
            Step(icon: "arrow.down.app", color: DeskTheme.geek, title: "Open Desk for Mac",
                 detail: "Install Desk on your Mac and allow Screen Recording and Accessibility.")
            Step(icon: "qrcode.viewfinder", color: DeskTheme.orange, title: "Scan one code",
                 detail: "Scan the QR code on your Mac, or enter its Desk ID and pairing code.")
            Step(icon: "globe", color: Color(red: 0.12, green: 0.54, blue: 0.54), title: "Take it anywhere",
                 detail: "Add Tailscale to both devices to reach your Mac away from home.")
            Button(action: onAdd) {
                Text("Add a Mac").font(.system(size: 17, weight: .semibold)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white, in: Capsule())
            }
            .padding(.top, 6)
        }
    }

    struct Step: View {
        let icon: String
        let color: Color
        let title: String
        let detail: String
        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 17, weight: .semibold))
                    Text(detail).font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .deskCard()
        }
    }
}

struct PairCodeSheet: View {
    let name: String
    let onCode: (String) -> Void
    @State private var code = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text("Pair with \(name)").font(.system(size: 22, weight: .bold)).padding(.top, 24)
            Text("Enter the 6-digit pairing code shown in Desk on the Mac.")
                .font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            TextField("000 000", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 32, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .focused($focused)
                .frame(minHeight: 60)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button {
                onCode(code.filter(\.isNumber))
            } label: {
                Text("Pair").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(isValid ? DeskTheme.accent : DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(!isValid)
            Spacer()
        }
        .padding(.horizontal, 24)
        .background(DeskTheme.background)
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
    }

    private var isValid: Bool { code.filter(\.isNumber).count == PairCode.length }
}
