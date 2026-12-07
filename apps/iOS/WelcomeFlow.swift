import SwiftUI
import Network

/// First-run setup, one plain step per screen with large text and buttons.
/// Welcome → practice the trackpad → put Desk on the Mac → allow two things on the Mac → (free trial) → scan the code.
struct WelcomeFlow: View {
    let onPair: (SavedMac, String, NWEndpoint?) -> Void
    let onFinish: () -> Void

    @ObservedObject private var billing = BillingStore.shared
    @ObservedObject private var discovery = Discovery.shared
    @State private var step = 0
    @State private var showScanner = false
    @State private var showTyping = false
    @State private var showPaywall = false

    static let downloadURL = URL(string: "https://qxicmbqqyedtggaowvrr.supabase.co/storage/v1/object/public/desk-downloads/Desk.dmg")!

    private var steps: [Step] {
        var s: [Step] = [.welcome, .practice, .install, .permissions]
        if billing.billingEnabled && !billing.isUnlimited { s.append(.trial) }
        s.append(.scan)
        return s
    }
    private enum Step { case welcome, practice, install, permissions, trial, scan }

    var body: some View {
        let list = steps
        let current = list[min(step, list.count - 1)]
        VStack(spacing: 0) {
            HStack {
                if step > 0 {
                    DeskIconButton(systemImage: "chevron.left", label: "Back") { withAnimation { step -= 1 } }
                } else {
                    DeskAppMark()
                    Text("Desk").font(.system(size: 19, weight: .semibold)).foregroundStyle(DeskTheme.textPrimary)
                }
                Spacer()
                Button("Skip setup") { onFinish() }
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(DeskTheme.textSecondary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(DeskTheme.panelRaised, in: Capsule())
                    .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
            }
            .padding(.horizontal, 16)

            ProgressDots(count: list.count, index: step)
                .padding(.vertical, 8)
                .accessibilityLabel("Step \(step + 1) of \(list.count)")

            ScrollView {
                Group {
                    switch current {
                    case .welcome: welcome
                    case .practice: PracticePad()
                    case .install: install
                    case .permissions: permissions
                    case .trial: trial
                    case .scan: scan
                    }
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }

            if current != .scan && current != .trial {
                BigButton(title: nextTitle(current), prominent: true) { next() }
                    .padding(.horizontal, 24).padding(.bottom, 16)
            }
        }
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { discovery.start() }
        .task { await billing.refresh() }
        .sheet(isPresented: $showScanner) { scanner }
        .sheet(isPresented: $showTyping) {
            AddMacView { mac, code, endpoint in
                showTyping = false
                onPair(mac, code, endpoint)
            }
        }
        // The plans show by themselves on this step; closing them ("Not now") carries on with setup.
        .sheet(isPresented: $showPaywall, onDismiss: { next() }) { PaywallView() }
    }

    private func next() { withAnimation { step = min(step + 1, steps.count - 1) } }

    private func nextTitle(_ s: Step) -> String {
        switch s {
        case .welcome: return "Let's start"
        case .practice: return "Next"
        case .install: return "Desk is open on my Mac"
        case .permissions: return "I see a code on my Mac"
        default: return "Next"
        }
    }

    // MARK: Screens

    private var welcome: some View {
        VStack(spacing: 22) {
            Image(systemName: "laptopcomputer.and.iphone")
                .font(.system(size: 40, weight: .light)).foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 96, height: 96)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                .padding(.top, 24)
                .accessibilityHidden(true)
            Text("Use your Mac from your iPhone")
                .font(.system(.largeTitle, weight: .light)).tracking(-0.8)
                .foregroundStyle(DeskTheme.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("See your Mac's screen on your phone and control it with your finger, from the couch or across town.")
                .font(.title3).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            InfoRow(icon: "clock", text: "Setup takes about 3 minutes. We'll go one step at a time.")
            InfoRow(icon: "lock.shield", text: "Private: your iPhone talks to your Mac directly, encrypted. Only your phone can get in.")
            InfoRow(icon: "wrench.and.screwdriver", text: "Stuck? Emma, Desk’s AI Mac tech, can find and fix problems for you.")
        }
    }

    private var install: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(text: "Put Desk on your Mac", subtitle: "Your Mac needs the free Desk app too. Send yourself the link:")
            ShareLink(item: WelcomeFlow.downloadURL,
                      subject: Text("Desk for Mac"),
                      message: Text("Open this on your Mac to download Desk for Mac.")) {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.up").accessibilityHidden(true)
                    Text("Send the link to my Mac")
                }
            }
            .buttonStyle(.desk(.primary))
            NumberedStep(n: 1, text: "Tap the button above, then choose **AirDrop** and your Mac. (Or Mail or Messages, then open it on the Mac.)")
            NumberedStep(n: 2, text: "On your Mac, open the link. It downloads **Desk.dmg**; open that file from Downloads.")
            NumberedStep(n: 3, text: "Drag the Desk icon into **Applications**, then open Desk. If your Mac asks \u{201C}Are you sure?\u{201D}, click **Open**.")
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(text: "Say yes on your Mac", subtitle: "Desk on your Mac walks you through two switches. They let your phone see the screen and move the pointer.")
            NumberedStep(n: 1, text: "**Screen Recording**: so your iPhone can see the Mac's screen.")
            NumberedStep(n: 2, text: "**Accessibility**: so your taps and typing work on the Mac.")
            NumberedStep(n: 3, text: "When both show a green check, Desk on your Mac shows a big square code. Keep it on screen.")
            InfoRow(icon: "hand.raised", text: "Desk only works while you allow it. You can turn it off any time in Desk on the Mac.")
        }
    }

    private var trial: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(text: "Try everything free for \(billing.pricing.trial_days) days",
                  subtitle: "Unlimited use on all your devices. Cancel any time before it ends and you pay nothing.")
            if let promo = billing.pricing.promo { PromoBanner(promo: promo) }
            InfoRow(icon: "gift", text: "Or stay on the free plan: \(billing.pricing.allowance.remoteMinutes) minutes of remote control and \(billing.pricing.allowance.emma) Emma messages every day.")
            InfoRow(icon: "infinity", text: "Unlimited devices on one plan: every iPhone, iPad and Mac you own.")
            BigButton(title: "See plans", prominent: true) { showPaywall = true }
            BigButton(title: "Not now") { next() }
        }
        .onAppear { if !UserDefaults.standard.bool(forKey: "paywall.seen") { showPaywall = true } }
    }

    private var scan: some View {
        VStack(alignment: .leading, spacing: 20) {
            Title(text: "Scan the code on your Mac", subtitle: "Point your iPhone's camera at the square code in Desk on your Mac. That's it.")
            Image(systemName: "qrcode.viewfinder")
                .font(.system(size: 72, weight: .light)).foregroundStyle(DeskTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            BigButton(title: "Open the camera", systemImage: "camera.fill", prominent: true) { showScanner = true }
            BigButton(title: "Type the numbers instead", systemImage: "keyboard") { showTyping = true }
            if let n = discovery.nearby.first {
                HStack(spacing: 8) {
                    DeskDot(DeskTheme.success)
                    Text("Found \u{201C}\(n.name)\u{201D} on your Wi-Fi.")
                        .font(.body).foregroundStyle(DeskTheme.success)
                }
            }
        }
    }

    private var scanner: some View {
        ZStack(alignment: .top) {
            QRScannerView { s in
                showScanner = false
                guard let p = PairingPayload(string: s) else { return }
                let (mac, code) = AddMacView.mac(from: p)
                let endpoint = discovery.nearby.first { !p.deskID.isEmpty && $0.deskID == p.deskID }?.endpoint
                onPair(mac, code, endpoint)
            }
            .ignoresSafeArea()
            Text("Point at the square code on your Mac")
                .font(.headline)
                .foregroundStyle(DeskTheme.textPrimary)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(DeskTheme.panel.opacity(0.92), in: Capsule())
                .overlay(Capsule().strokeBorder(DeskTheme.hairlineStrong))
                .padding(.top, 24)
        }
    }
}

// MARK: - Pieces

private struct Title: View {
    let text: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(.largeTitle, weight: .light)).tracking(-0.8)
                .foregroundStyle(DeskTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.title3).foregroundStyle(DeskTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct InfoRow: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(DeskTheme.textSecondary)
                .frame(width: 32, height: 32)
                .background(DeskTheme.panelRaised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                .accessibilityHidden(true)
            Text(text).font(.body).foregroundStyle(DeskTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .deskCard()
        .accessibilityElement(children: .combine)
    }
}

private struct NumberedStep: View {
    let n: Int
    let text: LocalizedStringKey
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(.system(size: 14, weight: .medium, design: .monospaced)).foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 34, height: 34)
                .background(DeskTheme.panelRaised, in: Circle())
                .overlay(Circle().strokeBorder(DeskTheme.hairlineStrong))
                .accessibilityHidden(true)
            Text(text).font(.body).foregroundStyle(DeskTheme.textPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Step \(n). ") + Text(text))
    }
}

private struct ProgressDots: View {
    let count: Int
    let index: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i <= index ? DeskTheme.textPrimary : DeskTheme.panelRaised)
                    .frame(width: i == index ? 28 : 8, height: 8)
            }
        }
    }
}

/// A pretend Mac screen with a pointer, and a trackpad below it. Teaches move and tap without needing a Mac.
struct PracticePad: View {
    @State private var cursor = CGPoint(x: 0.2, y: 0.3)
    @State private var lastTranslation = CGSize.zero
    @State private var moved = false
    @State private var clicked = false
    @State private var target = CGPoint(x: 0.75, y: 0.65)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Try the trackpad").font(.system(.largeTitle, weight: .light)).tracking(-0.8)
                    .foregroundStyle(DeskTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(instruction).font(.title3).foregroundStyle(clicked ? DeskTheme.success : DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            GeometryReader { g in
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [DeskTheme.panelRaised, DeskTheme.panel],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
                    Image(systemName: clicked ? "checkmark.circle.fill" : "star.fill")
                        .font(.system(size: 34)).foregroundStyle(clicked ? DeskTheme.success : DeskTheme.dotYellow)
                        .position(x: target.x * g.size.width, y: target.y * g.size.height)
                    Image(systemName: "cursorarrow")
                        .font(.system(size: 26)).foregroundStyle(.white).shadow(radius: 2)
                        .position(x: cursor.x * g.size.width + 6, y: cursor.y * g.size.height + 10)
                }
            }
            .aspectRatio(16 / 10, contentMode: .fit)
            .accessibilityHidden(true)

            RoundedRectangle(cornerRadius: DeskTheme.radiusLarge, style: .continuous)
                .fill(DeskTheme.trackpad)
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusLarge, style: .continuous).stroke(DeskTheme.hairline))
                .overlay(Text("trackpad").font(DeskType.label).foregroundStyle(DeskTheme.textTertiary))
                .frame(height: 200)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let dx = v.translation.width - lastTranslation.width
                            let dy = v.translation.height - lastTranslation.height
                            lastTranslation = v.translation
                            cursor.x = min(1, max(0, cursor.x + dx / 280))
                            cursor.y = min(1, max(0, cursor.y + dy / 180))
                            if abs(v.translation.width) + abs(v.translation.height) > 20 { moved = true }
                        }
                        .onEnded { v in
                            lastTranslation = .zero
                            if abs(v.translation.width) + abs(v.translation.height) < 8 { click() }
                        }
                )
                .accessibilityElement()
                .accessibilityLabel("Practice trackpad")
                .accessibilityHint("Slide one finger to move the pointer. Tap to click.")
                .accessibilityAction { cursor = target; moved = true; click() }

            if clicked {
                Button("Try again") { clicked = false; moved = false; cursor = CGPoint(x: 0.2, y: 0.3) }
                    .buttonStyle(.desk(.secondary, fullWidth: false))
            }
        }
    }

    private var instruction: String {
        if clicked { return "Perfect! That's all there is to it. Two fingers scroll, and a two-finger tap is a right-click." }
        if moved { return "Now move the pointer onto the star and tap the trackpad once to click it." }
        return "Slide one finger on the dark area below to move the pointer."
    }

    private func click() {
        let d = hypot(cursor.x - target.x, (cursor.y - target.y) * 0.625)
        if d < 0.09 {
            clicked = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
