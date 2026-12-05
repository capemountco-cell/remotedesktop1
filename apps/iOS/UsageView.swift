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
            HStack {
                CircleButton(systemImage: "xmark", label: "Close") { dismiss() }
                Spacer()
                Text("Usage").font(.system(size: 17, weight: .semibold))
                Spacer()
                CircleButton(systemImage: "arrow.clockwise", label: "Refresh") {
                    Task { spinning = true; await billing.refresh(fresh: true); spinning = false }
                }
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(spinning ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: spinning)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if billing.isUnlimited {
                        unlimitedCard
                    } else {
                        headsUp
                        Meter(title: "Remote control", detail: "\(u.remote_used) of \(u.remote_limit) min",
                              fraction: u.remoteFraction, resets: resetText)
                        Meter(title: "Emma", detail: "\(u.emma_used) of \(u.emma_limit) messages",
                              fraction: u.emmaFraction, resets: resetText)
                        Button { showPaywall = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "creditcard").font(.system(size: 18)).accessibilityHidden(true)
                                Text("Get unlimited").font(.system(size: 16))
                                Spacer()
                            }
                            .foregroundStyle(Color(red: 0.24, green: 0.61, blue: 1))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 52)
                            .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }

                    Text("Pay as you go").font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                        .padding(.horizontal, 4).padding(.top, 8)
                    VStack(spacing: 0) {
                        Toggle(isOn: Binding(get: { billing.card.auto_pass }, set: { on in Task { await billing.setAutoPass(on) } })) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Auto 24-hour pass").font(.system(size: 16))
                                Text(autoPassDetail).font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(DeskTheme.accent)
                        .disabled(!billing.card.saved)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        Divider().overlay(Color(white: 0.2)).padding(.leading, 16)
                        Button { Task { await billing.setupCard() } } label: {
                            HStack {
                                Text("Card").foregroundStyle(DeskTheme.textPrimary)
                                Spacer()
                                Text(billing.card.saved ? billing.card.label : "Add a card")
                                    .foregroundStyle(billing.card.saved ? Color(white: 0.78) : DeskTheme.accent)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DeskTheme.textTertiary)
                            }
                            .font(.system(size: 16))
                            .padding(.horizontal, 16).frame(minHeight: 48)
                        }
                        Divider().overlay(Color(white: 0.2)).padding(.leading, 16)
                        Button { Task { await billing.buyPass() } } label: {
                            HStack {
                                Text("Buy a 24-hour pass").foregroundStyle(DeskTheme.textPrimary)
                                Spacer()
                                if billing.busy { ProgressView() }
                                Text(BillingMath.money(billing.pricing.price(.day)?.sale_cents ?? 99))
                                    .foregroundStyle(Color(white: 0.78))
                            }
                            .font(.system(size: 16))
                            .padding(.horizontal, 16).frame(minHeight: 48)
                        }
                        .disabled(billing.busy)
                    }
                    .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Button { showPlan = true } label: {
                        HStack {
                            Text("Plan and devices")
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(DeskTheme.textTertiary)
                        }
                        .font(.system(size: 16)).foregroundStyle(DeskTheme.textPrimary)
                        .padding(.horizontal, 16).frame(minHeight: 48)
                        .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .background(Color(white: 0.086).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await billing.refresh(fresh: true) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showPlan) { PlanView() }
        .sheet(item: Binding(get: { showPaywall || showPlan ? nil : billing.checkoutURL }, set: { billing.checkoutURL = $0 }),
               onDismiss: { Task { await billing.refresh(fresh: true) } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
    }

    private var cardFill: Color { Color(white: 0.133) }

    private var resetText: String {
        guard let r = u.resetsDate else { return "Resets at midnight" }
        return "Resets \(r.formatted(date: .omitted, time: .shortened))"
    }

    private var autoPassDetail: String {
        let price = BillingMath.money(billing.pricing.price(.day)?.sale_cents ?? 99)
        return billing.card.saved
            ? "When you hit the free limit, buy a \(price) pass with your saved card and keep going."
            : "Add a card first. Then a \(price) pass is bought for you when the free limit runs out."
    }

    private var headsUp: some View {
        HStack(spacing: 16) {
            UsageRing(percent: u.percentUsed, size: 64)
            Text(headsUpText).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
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
            VStack(alignment: .leading, spacing: 4) {
                Text("Unlimited").font(.system(size: 17, weight: .semibold))
                Text(unlimitedDetail).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

/// The ring from the usage sheet: share of today's free allowance used, number in the middle.
struct UsageRing: View {
    let percent: Int
    var size: CGFloat = 36

    var body: some View {
        let f = Double(percent) / 100
        ZStack {
            Circle().stroke(Color(white: 0.23), lineWidth: size / 9)
            Circle().trim(from: 0, to: max(0.02, f))
                .stroke(color, style: StrokeStyle(lineWidth: size / 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(percent)").font(.system(size: size * 0.32, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.5).lineLimit(1).padding(size / 6)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(percent) percent of today's free use")
    }

    private var color: Color {
        percent >= 80 ? Color(red: 1, green: 0.54, blue: 0.5) : (percent >= 50 ? DeskTheme.warning : DeskTheme.accent)
    }
}

private struct Meter: View {
    let title: String
    let detail: String
    let fraction: Double
    let resets: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(size: 16))
                Spacer()
                Text(detail).font(.system(size: 15)).foregroundStyle(Color(white: 0.78))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(track)
                    Capsule().fill(fill).frame(width: max(6, g.size.width * fraction))
                }
            }
            .frame(height: 6)
            Text(resets).font(.system(size: 13)).foregroundStyle(DeskTheme.textSecondary)
        }
        .padding(16)
        .background(Color(white: 0.133), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(detail). \(resets)")
    }

    private var hot: Bool { fraction >= 0.8 }
    private var fill: Color { hot ? Color(red: 0.9, green: 0.33, blue: 0.29) : DeskTheme.accent }
    private var track: Color { hot ? Color(red: 0.29, green: 0.11, blue: 0.11) : Color(red: 0.04, green: 0.14, blue: 0.28) }
}

private struct CircleButton: View {
    let systemImage: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(width: 44, height: 44)
                .background(DeskTheme.panelRaised, in: Circle())
        }
        .accessibilityLabel(label)
    }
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
                    .font(.system(size: 13)).foregroundStyle(DeskTheme.textTertiary)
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
