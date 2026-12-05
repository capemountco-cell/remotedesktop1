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
    @ObservedObject private var billing = BillingStore.shared
    @AppStorage(Prefs.onboarded) private var onboarded = false
    @AppStorage("paywall.seen") private var paywallSeen = false
    @State private var showWelcome = false
    @State private var showPlan = false
    @State private var showPaywall = false
    @State private var pending: PendingConnect?
    @State private var snapshotVersion = 0

    /// A connection waiting for the user to start a trial or buy a pass.
    struct PendingConnect {
        let mac: SavedMac
        let code: String?
        let endpoint: NWEndpoint?
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if store.macs.isEmpty {
                        OnboardingCards(onAdd: { showWelcome = true })
                    } else {
                        ForEach(store.macs) { mac in
                            MacCard(mac: mac, nearby: discovery.nearby(for: mac) != nil, snapshotVersion: snapshotVersion,
                                    onConnect: { open(mac) },
                                    onWake: { toast = SessionController.wake(mac) },
                                    onRename: { renaming = mac; renameText = mac.name },
                                    onForget: { MacSnapshot.remove(for: mac.id); store.remove(mac) })
                        }
                    }
                    let unpaired = discovery.nearby.filter { n in !store.macs.contains { $0.deskID == n.deskID && !n.deskID.isEmpty } }
                    if !unpaired.isEmpty {
                        Text("Found on this Wi-Fi")
                            .font(.system(.footnote, weight: .semibold)).foregroundStyle(DeskTheme.textSecondary)
                            .padding(.top, 6)
                        ForEach(unpaired) { n in
                            Button { pairTarget = n } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: MacIcon.symbol(model: nil, name: n.name)).font(.system(size: 22)).foregroundStyle(DeskTheme.accent)
                                        .frame(width: 44, height: 44)
                                        .background(DeskTheme.accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(n.name).font(.headline)
                                        Text("Tap to pair").font(.system(.footnote)).foregroundStyle(DeskTheme.textSecondary)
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
                ToolbarItem(placement: .topBarLeading) {
                    if showsPlanButton {
                    Button { showPlan = true } label: {
                        UsagePill(summary: usageSummary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Usage")
                    .accessibilityValue(planAccessibilityValue)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Add a Mac")
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.system(.footnote, weight: .medium)).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(20)
                        .onTapGesture { self.toast = nil }
                        .task { try? await Task.sleep(for: .seconds(4)); self.toast = nil }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            discovery.start()
            if !onboarded && store.macs.isEmpty { showWelcome = true }
        }
        .task {
            // Returning users who never saw the plans get them once, and can close them.
            try? await Task.sleep(for: .seconds(1.2))
            if onboarded && !paywallSeen && !showWelcome && billing.billingEnabled && !billing.isUnlimited { showPaywall = true }
        }
        .task { await billing.refresh() }
        .onChange(of: billing.message) { _, m in if let m { toast = m; billing.message = nil } }
        .fullScreenCover(isPresented: $showWelcome) {
            WelcomeFlow(onPair: { mac, code, endpoint in
                onboarded = true
                showWelcome = false
                // Let the setup screen finish closing before the session screen opens.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    startPairing(mac: mac, code: code, endpoint: endpoint)
                }
            }, onFinish: {
                onboarded = true
                showWelcome = false
            })
        }
        .sheet(isPresented: $showPlan) { UsageView() }
        .sheet(isPresented: $showPaywall, onDismiss: resumePending) {
            PaywallView(reason: pending == nil ? nil : "You've used today's \(billing.todayUsage.remote_limit) free minutes of remote control.")
        }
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
            SessionView(session: s) { note in
                session = nil
                snapshotVersion += 1
                if let note { toast = note }
            }
        }
        .onOpenURL { url in
            if url.scheme == "desk" && url.host == "checkout" {
                billing.checkoutURL = nil
                Task { await billing.confirmPurchase() }
                return
            }
            // desk://pair links (e.g. scanned with the Camera app)
            guard let p = PairingPayload(string: url.absoluteString) else { return }
            let (mac, code) = AddMacView.mac(from: p)
            startPairing(mac: mac, code: code, endpoint: nil)
        }
    }

    /// While Desk is free there's no plan to show, so the ring would only be a puzzle.
    private var showsPlanButton: Bool { billing.billingEnabled }

    private var usageSummary: BillingMath.UsageSummary {
        BillingMath.usageSummary(entitlement: billing.entitlement, usage: billing.todayUsage,
                                 unlimited: billing.isUnlimited, canConnect: billing.canConnect)
    }

    private var planAccessibilityValue: String {
        let e = billing.entitlement
        guard billing.isUnlimited else {
            let u = billing.todayUsage
            return "\(u.percentUsed) percent of today's free use. \(u.remoteLeft) minutes left."
        }
        if let end = e.endsDate, e.kind != "free" { return BillingMath.timeLeft(until: end) }
        return "Unlimited"
    }

    private func resumePending() {
        guard let p = pending else { return }
        pending = nil
        guard billing.canConnect else { return }
        if let code = p.code { startPairing(mac: p.mac, code: code, endpoint: p.endpoint) } else { open(p.mac) }
    }

    private func open(_ mac: SavedMac) {
        guard billing.canConnect else {
            pending = PendingConnect(mac: mac, code: nil, endpoint: nil)
            showPaywall = true
            return
        }
        let s = SessionController(mac: mac)
        session = s
        s.connect()
    }

    private func startPairing(mac: SavedMac, code: String, endpoint: NWEndpoint?) {
        guard billing.canConnect else {
            pending = PendingConnect(mac: mac, code: code, endpoint: endpoint)
            showPaywall = true
            return
        }
        let s = SessionController(mac: mac)
        session = s
        s.connect(pairingCode: code, preferred: endpoint)
    }
}

struct MacCard: View {
    let mac: SavedMac
    let nearby: Bool
    var snapshotVersion = 0
    let onConnect: () -> Void
    let onWake: () -> Void
    let onRename: () -> Void
    let onForget: () -> Void

    @State private var snapshot: UIImage?
    @State private var confirmForget = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let snapshot {
                Button(action: onConnect) {
                    Image(uiImage: snapshot).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 170)
                        .clipped()
                        .overlay(alignment: .bottomLeading) {
                            Text("Last time").font(.system(size: 12, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule()).padding(8)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Connect to \(mac.name)")
            }
            HStack(spacing: 14) {
                Image(systemName: mac.symbol).font(.system(size: 26)).foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(LinearGradient(colors: [DeskTheme.panelRaised, DeskTheme.key], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(mac.name).font(.system(.title3, weight: .semibold))
                    HStack(spacing: 6) {
                        Circle().fill(nearby ? DeskTheme.success : DeskTheme.textTertiary).frame(width: 7, height: 7)
                        Text(statusText).font(.system(.footnote)).foregroundStyle(DeskTheme.textSecondary)
                    }
                }
                Spacer()
                Menu {
                    actions
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .foregroundStyle(DeskTheme.textSecondary)
                }
                .accessibilityLabel("More for \(mac.name)")
            }
            Button("Connect", action: onConnect)
                .buttonStyle(.desk(.primary))
        }
        .deskCard()
        .contextMenu { actions }
        .confirmationDialog("Forget \u{201C}\(mac.name)\u{201D}?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget Mac", role: .destructive) { onForget() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll need the pairing code from the Mac to add it again.")
        }
        .onAppear { snapshot = MacSnapshot.image(for: mac.id) }
        .onChange(of: snapshotVersion) { _, _ in snapshot = MacSnapshot.image(for: mac.id) }
    }

    /// The same three actions in the "…" menu and the long-press menu. Forgetting always asks first.
    @ViewBuilder private var actions: some View {
        Button { onWake() } label: { Label("Wake Mac", systemImage: "power") }
        Button { onRename() } label: { Label("Rename", systemImage: "pencil") }
        Button(role: .destructive) { confirmForget = true } label: { Label("Forget this Mac", systemImage: "trash") }
    }

    private var statusText: String {
        if nearby { return "On this Wi-Fi" }
        if let d = mac.lastConnected { return "Last used \(d.formatted(.relative(presentation: .named)))" }
        return "Paired"
    }
}

/// Home's usage in words: a small ring and "12 min left", "Trial · 3 days", "Pass · 5h", "Unlimited" or "Out of time".
struct UsagePill: View {
    let summary: BillingMath.UsageSummary

    private var tint: Color { summary.isOut ? DeskTheme.danger : DeskTheme.accent }

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.18), lineWidth: 2.5)
                Circle().trim(from: 0, to: max(0.02, min(1, summary.fraction)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 14, height: 14)
            Text(summary.text)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
        }
        .foregroundStyle(summary.isOut ? DeskTheme.danger : DeskTheme.textPrimary)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(summary.isOut ? DeskTheme.danger.opacity(0.18) : DeskTheme.panel, in: Capsule())
    }
}

/// First-run explainer, styled after the reference site's step cards.
struct OnboardingCards: View {
    let onAdd: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Mac, in your hands.").font(.system(.title, weight: .bold))
                Text("Control your Mac from your iPhone like you're sitting at it — and get an AI IT partner when something breaks.")
                    .font(.system(.callout)).foregroundStyle(DeskTheme.textSecondary)
            }
            .padding(.bottom, 4)
            Step(icon: "arrow.down.app", color: DeskTheme.geek, title: "Open Desk for Mac",
                 detail: "Install Desk on your Mac and allow Screen Recording and Accessibility.")
            Step(icon: "qrcode.viewfinder", color: DeskTheme.orange, title: "Scan one code",
                 detail: "Scan the QR code on your Mac, or enter its Desk ID and pairing code.")
            Step(icon: "globe", color: Color(red: 0.12, green: 0.54, blue: 0.54), title: "Take it anywhere",
                 detail: "Add Tailscale to both devices to reach your Mac away from home.")
            Button("Start setup", action: onAdd)
                .buttonStyle(.desk(.primary))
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
                    Text(title).font(.headline)
                    Text(detail).font(.system(.subheadline)).foregroundStyle(DeskTheme.textSecondary)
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
            Text("Pair with \(name)").font(.system(.title2, weight: .bold)).padding(.top, 24)
            Text("Enter the 6-digit pairing code shown in Desk on the Mac.")
                .font(.system(.subheadline)).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            TextField("000 000", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(.title, design: .monospaced, weight: .semibold))
                .multilineTextAlignment(.center)
                .focused($focused)
                .frame(minHeight: 60)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Button("Pair") { onCode(code.filter(\.isNumber)) }
                .buttonStyle(.desk(.primary))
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
