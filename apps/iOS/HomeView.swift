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
                VStack(alignment: .leading, spacing: 14) {
                    header
                    DeskTitle("Your Macs", muted: store.macs.isEmpty ? nil : "\(store.macs.count)")
                        .padding(.top, 6)
                    if showsUsageCards {
                        usageCards
                    }
                    if store.macs.isEmpty {
                        OnboardingCards(onAdd: { showWelcome = true })
                    } else {
                        DeskSectionLabel("Paired").padding(.top, 8)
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
                        DeskSectionLabel("Found on this Wi-Fi")
                            .padding(.top, 8)
                        ForEach(unpaired) { n in
                            Button { pairTarget = n } label: {
                                HStack(spacing: 12) {
                                    DeskDot(DeskTheme.dotYellow)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(n.name).font(.headline).foregroundStyle(DeskTheme.textPrimary)
                                        Text("Tap to pair").font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(DeskTheme.textTertiary)
                                        .accessibilityHidden(true)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                                .deskCard(padding: 14)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Pair with this Mac")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(DeskTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.system(.footnote, weight: .medium)).multilineTextAlignment(.center)
                        .foregroundStyle(DeskTheme.textPrimary)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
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

    /// Today's numbers show once the server has answered at least once (or a cached answer exists).
    private var showsUsageCards: Bool { billing.billingEnabled && billing.checkedAt != nil }

    /// Desk's mark and name, with Usage and Add a Mac on the right.
    private var header: some View {
        HStack(spacing: 10) {
            DeskAppMark()
            Text("Desk").font(.system(size: 19, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if showsPlanButton {
                DeskIconButton(systemImage: "clock", label: "Usage") { showPlan = true }
                    .accessibilityValue(planAccessibilityValue)
            }
            DeskIconButton(systemImage: "plus", label: "Add a Mac") { showAdd = true }
        }
        .padding(.top, 8)
    }

    /// Two stat cards from today's real usage; tapping either opens Usage.
    private var usageCards: some View {
        let u = billing.todayUsage
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return Button { showPlan = true } label: {
            LazyVGrid(columns: columns, spacing: 12) {
                if billing.isUnlimited {
                    DeskStatCard("Remote control", value: "Unlimited", note: usageSummary.text)
                    DeskStatCard("Emma", value: "Unlimited", note: "no daily limit")
                } else {
                    DeskStatCard("Free today", value: "\(u.remoteLeft) min",
                                 highlight: "\(u.remote_used) of \(u.remote_limit)", note: "used")
                    DeskStatCard("Emma", value: "\(u.emmaLeft) left",
                                 highlight: "\(u.emma_used) of \(u.emma_limit)", note: "asked")
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Usage")
    }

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
                            Text("last time").font(DeskType.label)
                                .foregroundStyle(DeskTheme.textPrimary)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(DeskTheme.background.opacity(0.75), in: Capsule())
                                .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                                .padding(8)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(DeskTheme.hairline))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Connect to \(mac.name)")
            }
            HStack(spacing: 14) {
                Image(systemName: mac.symbol).font(.system(size: 20)).foregroundStyle(DeskTheme.textPrimary)
                    .frame(width: 46, height: 46)
                    .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(mac.name).font(.system(.title3, weight: .semibold))
                            .foregroundStyle(DeskTheme.textPrimary)
                            .lineLimit(1)
                        DeskDot(DeskTheme.dot(for: mac.name), size: 7)
                    }
                    Text(metaText).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                Text(nearby ? "● nearby" : "○ away")
                    .font(DeskType.meta)
                    .foregroundStyle(nearby ? DeskTheme.success : DeskTheme.textTertiary)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel(nearby ? "On this Wi-Fi" : "Not on this Wi-Fi")
            }
            HStack(spacing: 10) {
                Button("Connect", action: onConnect)
                    .buttonStyle(DeskCompactPrimaryStyle())
                DeskIconButton(systemImage: "power", label: "Wake \(mac.name)", action: onWake)
                Menu {
                    actions
                } label: {
                    DeskIconLabel(systemImage: "ellipsis")
                }
                .accessibilityLabel("More for \(mac.name)")
            }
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

    private var metaText: String {
        if let d = mac.lastConnected { return "used \(d.formatted(.relative(presentation: .named)))" }
        return "paired"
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
            VStack(alignment: .leading, spacing: 8) {
                DeskSectionLabel("Get started")
                Text("Control your Mac from your iPhone like you're sitting at it — and get an AI IT partner when something breaks.")
                    .font(.system(.callout)).foregroundStyle(DeskTheme.textSecondary)
            }
            .padding(.bottom, 4)
            Step(icon: "arrow.down.app", color: DeskTheme.dotPurple, title: "Open Desk for Mac",
                 detail: "Install Desk on your Mac and allow Screen Recording and Accessibility.")
            Step(icon: "qrcode.viewfinder", color: DeskTheme.dotYellow, title: "Scan one code",
                 detail: "Scan the QR code on your Mac, or enter its Desk ID and pairing code.")
            Step(icon: "globe", color: DeskTheme.dotBlue, title: "Take it anywhere",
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
                Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(DeskTheme.textPrimary)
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
            Text("Pair with \(name)").font(.system(size: 28, weight: .light)).tracking(-0.5)
                .foregroundStyle(DeskTheme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Text("Enter the 6-digit pairing code shown in Desk on the Mac.")
                .font(.system(.subheadline)).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            TextField("000 000", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(.title, design: .monospaced, weight: .semibold))
                .multilineTextAlignment(.center)
                .focused($focused)
                .tracking(4)
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(minHeight: 60)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            Button("Pair") { onCode(code.filter(\.isNumber)) }
                .buttonStyle(.desk(.primary))
                .disabled(!isValid)
            Spacer()
        }
        .padding(.horizontal, 24)
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
    }

    private var isValid: Bool { code.filter(\.isNumber).count == PairCode.length }
}
