import SwiftUI

/// "Usage": today's free remote minutes and Emma messages, when they reset, and the ways to get more
/// (a plan, a 24-hour pass, or the pay-as-you-go switch that buys a pass with the saved card).
struct UsageView: View {
    @ObservedObject private var billing = BillingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false
    @State private var showPlan = false
    @State private var spinning = false

    private var u: Usage { billing.todayUsage }

    var body: some View {
        VStack(spacing: 0) {
            DeskSheetHeader(title: "Usage", onLeading: { dismiss() }) {
                DeskIconButton(systemImage: "arrow.clockwise", label: "Refresh") {
                    Task { spinning = true; await billing.refresh(fresh: true); spinning = false }
                }
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(spinning ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: spinning)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    DeskTitle(Date().formatted(.dateTime.month(.wide)), muted: Date().formatted(.dateTime.year()))
                        .padding(.top, 4).padding(.bottom, 4)

                    if billing.isUnlimited {
                        unlimitedCard
                    } else {
                        headsUp
                        Meter(title: "Remote control", used: u.remote_used, limit: u.remote_limit, unit: "min",
                              left: "\(u.remoteLeft) min left", fraction: u.remoteFraction,
                              color: DeskTheme.dotBlue, resets: resetText)
                        Meter(title: "Emma", used: u.emma_used, limit: u.emma_limit, unit: "messages",
                              left: "\(u.emmaLeft) left", fraction: u.emmaFraction,
                              color: DeskTheme.dotPurple, resets: resetText)
                    }

                    DeskSectionLabel("Payment").padding(.top, 10)
                    paymentCard

                    DeskSectionLabel("Pay as you go").padding(.top, 10)
                    VStack(spacing: 0) {
                        Toggle(isOn: Binding(get: { billing.card.auto_pass }, set: { on in Task { await billing.setAutoPass(on) } })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Auto 24-hour pass").font(.system(size: 16)).foregroundStyle(DeskTheme.textPrimary)
                                Text(autoPassDetail).font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(DeskTheme.success)
                        .disabled(!billing.card.saved)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        Rectangle().fill(DeskTheme.hairline).frame(height: 1).padding(.leading, 16)
                        Button { Task { await billing.buyPass() } } label: {
                            HStack {
                                Text("Buy a 24-hour pass").foregroundStyle(DeskTheme.textPrimary)
                                Spacer()
                                if billing.busy { ProgressView() }
                                Text(BillingMath.money(billing.pricing.price(.day)?.sale_cents ?? 99))
                                    .font(DeskType.meta)
                                    .foregroundStyle(DeskTheme.textSecondary)
                            }
                            .font(.system(size: 16))
                            .padding(.horizontal, 16).frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(billing.busy)
                    }
                    .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))

                    if !billing.isUnlimited {
                        Button("Get unlimited") { showPaywall = true }
                            .buttonStyle(.desk(.primary))
                            .padding(.top, 8)
                    }

                    Button { showPlan = true } label: {
                        HStack {
                            Text("Plan and devices")
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DeskTheme.textTertiary)
                                .accessibilityHidden(true)
                        }
                        .font(.system(size: 16)).foregroundStyle(DeskTheme.textPrimary)
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        .contentShape(Rectangle())
                        .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairline))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await billing.refresh(fresh: true) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showPlan) { PlanView() }
        .sheet(item: Binding(get: { showPaywall || showPlan ? nil : billing.checkoutURL }, set: { billing.checkoutURL = $0 }),
               onDismiss: { Task { await billing.refresh(fresh: true) } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
    }

    private var resetText: String {
        "resets \(u.resetClockText)"
    }

    private var autoPassDetail: String {
        let price = BillingMath.money(billing.pricing.price(.day)?.sale_cents ?? 99)
        return billing.card.saved
            ? "When you hit the free limit, buy a \(price) pass with your saved card and keep going."
            : "Add a card first. Then a \(price) pass is bought for you when the free limit runs out."
    }

    /// The saved card, drawn small, or a way to add one. Tapping opens Stripe.
    private var paymentCard: some View {
        Button { Task { await billing.setupCard() } } label: {
            HStack(spacing: 14) {
                MiniCard(last4: billing.card.last4, saved: billing.card.saved)
                VStack(alignment: .leading, spacing: 4) {
                    Text(billing.card.saved ? billing.card.label : "Add a card")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(DeskTheme.textPrimary)
                    Text(cardMeta).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DeskTheme.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .deskCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(billing.card.saved ? "Card, \(billing.card.label)" : "Add a card")
    }

    private var cardMeta: String {
        guard billing.card.saved else { return "Saved with Stripe" }
        if let exp = billing.card.exp { return "exp \(exp) · Saved with Stripe" }
        return "Saved with Stripe"
    }

    private var headsUp: some View {
        HStack(alignment: .top, spacing: 12) {
            DeskDot(headsUpColor).padding(.top, 5)
            Text(headsUpText).font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .deskCard()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(u.percentUsed) percent of today's free use. \(headsUpText)")
    }

    private var headsUpColor: Color {
        if u.remoteLeft == 0 { return DeskTheme.danger }
        if u.emmaLeft == 0 || u.remoteLeft <= 5 { return DeskTheme.dotYellow }
        return DeskTheme.success
    }

    private var headsUpText: String {
        if u.remoteLeft == 0 { return "You've used today's free remote time. Get a plan or a 24-hour pass to keep going." }
        if u.emmaLeft == 0 { return "You've used today's free messages with Emma. Remote control still works." }
        if u.remoteLeft <= 5 { return "Heads up. You have \(u.remoteLeft) free minutes of remote control left today." }
        return "You're on the free plan: \(u.remoteLeft) minutes and \(u.emmaLeft) Emma messages left today."
    }

    private var unlimitedCard: some View {
        let e = billing.entitlement
        return HStack(spacing: 16) {
            PlanRing(fraction: BillingMath.remainingFraction(kind: e.kind, endsAt: e.endsDate), label: "∞", size: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    DeskDot(DeskTheme.success)
                    Text("Unlimited").font(DeskType.stat).tracking(-0.8).foregroundStyle(DeskTheme.textPrimary)
                }
                Text(unlimitedDetail).font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .deskCard()
        .accessibilityElement(children: .combine)
    }

    private var unlimitedDetail: String {
        let e = billing.entitlement
        switch e.kind {
        case "trial": return e.endsDate.map { "Free trial · \(BillingMath.timeLeft(until: $0))" } ?? "Free trial"
        case "pass": return e.endsDate.map { "24-hour pass · \(BillingMath.timeLeft(until: $0))" } ?? "24-hour pass"
        case "subscription": return e.plan == "annual" ? "Yearly plan" : "Monthly plan"
        default: return "No daily limits."
        }
    }
}

/// A small tilted card with the last four digits, for the Payment row.
private struct MiniCard: View {
    let last4: String?
    let saved: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(LinearGradient(colors: [DeskTheme.key, DeskTheme.panelRaised], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
            if saved, let last4 {
                Text("•••• \(last4)").font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(DeskTheme.textPrimary)
                    .padding(6)
            } else {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 58, height: 38)
        .rotationEffect(.degrees(-8))
        .frame(width: 62, height: 46)
        .accessibilityHidden(true)
    }
}

/// The ring from the usage sheet: share of today's free allowance used, number in the middle.
struct UsageRing: View {
    let percent: Int
    var size: CGFloat = 36

    var body: some View {
        let f = Double(percent) / 100
        ZStack {
            Circle().stroke(DeskTheme.panelRaised, lineWidth: size / 9)
            Circle().trim(from: 0, to: max(0.02, f))
                .stroke(color, style: StrokeStyle(lineWidth: size / 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(percent)").font(.system(size: size * 0.32, weight: .medium, design: .monospaced))
                .minimumScaleFactor(0.5).lineLimit(1).padding(size / 6)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(percent) percent of today's free use")
    }

    private var color: Color {
        percent >= 80 ? DeskTheme.danger : (percent >= 50 ? DeskTheme.dotYellow : DeskTheme.dotBlue)
    }
}

/// One allowance: dot and title, "12 of 30 min", a glowing bar, and what's left with the reset time.
private struct Meter: View {
    let title: String
    let used: Int
    let limit: Int
    let unit: String
    let left: String
    let fraction: Double
    let color: Color
    let resets: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                DeskDot(barColor)
                Text(title).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(used)").font(DeskType.stat).tracking(-0.8).foregroundStyle(DeskTheme.textPrimary)
                Text("of \(limit) \(unit)").font(.system(size: 15)).foregroundStyle(DeskTheme.textTertiary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(DeskTheme.panelRaised)
                    Capsule().fill(barColor)
                        .frame(width: max(6, g.size.width * fraction))
                        .shadow(color: barColor.opacity(0.55), radius: 5)
                }
            }
            .frame(height: 6)
            (Text(left).foregroundColor(DeskTheme.success) + Text(" · \(resets)").foregroundColor(DeskTheme.textTertiary))
                .font(DeskType.meta)
                .lineLimit(2)
        }
        .deskCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(used) of \(limit) \(unit). \(left), \(resets)")
    }

    private var barColor: Color { fraction >= 0.8 ? DeskTheme.danger : color }
}

/// Plan and payment rows for Settings: the plan, the saved card, pay as you go, and billing.
struct BillingRows: View {
    @ObservedObject private var billing = BillingStore.shared
    @State private var showPaywall = false
    @State private var showUsage = false

    var body: some View {
        VStack(spacing: 0) {
            row(title: "Plan", value: planText) { showUsage = true }
            row(title: "Card", value: billing.card.saved ? billing.card.label : "Add a card",
                valueColor: billing.card.saved ? DeskTheme.textSecondary : DeskTheme.accent) {
                Task { await billing.setupCard() }
            }
            if let exp = billing.card.exp, billing.card.saved {
                Text("Expires \(exp) · Saved with Stripe. Desk never sees the number.")
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
            }
            Toggle(isOn: Binding(get: { billing.card.auto_pass }, set: { on in Task { await billing.setAutoPass(on) } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto 24-hour pass").font(.system(size: 15))
                    Text("Pay as you go: \(BillingMath.money(billing.pricing.price(.day)?.sale_cents ?? 99)) when you hit the free limit.")
                        .font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                }
            }
            .tint(DeskTheme.success)
            .disabled(!billing.card.saved)
            .frame(minHeight: 52)
            if !billing.isUnlimited || billing.entitlement.kind == "pass" {
                row(title: "See plans", value: "", valueColor: DeskTheme.accent) { showPaywall = true }
            }
            if billing.entitlement.has_billing {
                row(title: "Invoices and cancel subscription", value: "") { Task { await billing.openManage() } }
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showUsage) { UsageView() }
        .sheet(item: Binding(get: { showPaywall || showUsage ? nil : billing.checkoutURL }, set: { billing.checkoutURL = $0 }),
               onDismiss: { Task { await billing.refresh(fresh: true) } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
        .task { await billing.refresh() }
    }

    private var planText: String {
        let e = billing.entitlement
        guard billing.isUnlimited else {
            return "Free · \(billing.todayUsage.remoteLeft) min left today"
        }
        switch e.kind {
        case "trial": return "Free trial" + (e.endsDate.map { " · \(BillingMath.timeLeft(until: $0))" } ?? "")
        case "pass": return "24-hour pass" + (e.endsDate.map { " · \(BillingMath.timeLeft(until: $0))" } ?? "")
        case "subscription": return e.plan == "annual" ? "Yearly" : "Monthly"
        default: return "Unlimited"
        }
    }

    private func row(title: String, value: String, valueColor: Color = DeskTheme.textSecondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(DeskTheme.textPrimary)
                Spacer()
                Text(value).foregroundStyle(valueColor).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(DeskTheme.textTertiary)
            }
            .font(.system(size: 15))
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
