import SwiftUI

/// "Get Desk Unlimited": selectable plan cards, sale prices, one big Continue button.
struct PaywallView: View {
    @ObservedObject private var billing = BillingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selected: BillingPlan = .annual
    @State private var showLink = false
    var reason: String? = nil

    private var pricing: Pricing { billing.pricing }
    private var trialDays: Int { billing.entitlement.trial_available && selected.isSubscription ? pricing.trial_days : 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body.weight(.semibold))
                            .foregroundStyle(DeskTheme.textSecondary)
                            .frame(width: 44, height: 44)
                            .background(DeskTheme.panelRaised, in: Circle())
                    }
                    .accessibilityLabel("Close")
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(reason == nil ? "Get Desk Unlimited" : "Keep using Desk")
                        .font(.system(.largeTitle, design: .serif, weight: .regular))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(reason ?? "Use your Mac from your iPhone as much as you like, on every device you own.")
                        .font(.body).foregroundStyle(DeskTheme.textSecondary)
                }

                if let promo = pricing.promo {
                    PromoBanner(promo: promo)
                }

                VStack(spacing: 12) {
                    ForEach(BillingPlan.allCases) { plan in
                        PlanCard(plan: plan, price: pricing.price(plan), selected: selected == plan,
                                 savings: plan == .annual ? annualSavings : 0,
                                 trialDays: billing.entitlement.trial_available && plan.isSubscription ? pricing.trial_days : 0) {
                            selected = plan
                        }
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "infinity").font(.title3.weight(.semibold)).foregroundStyle(DeskTheme.accent)
                        .accessibilityHidden(true)
                    Text("**Unlimited devices.** One plan covers every iPhone, iPad and Mac you own. Add a device any time from Your plan.")
                        .font(.subheadline).foregroundStyle(DeskTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DeskTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))

                Button {
                    Task { await billing.startCheckout(selected) }
                } label: {
                    HStack(spacing: 8) {
                        if billing.busy { ProgressView().tint(.black) }
                        Text(continueTitle).font(.headline)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.white, in: Capsule())
                }
                .disabled(billing.busy)
                .accessibilityHint("Opens a secure Stripe payment page")

                Text(fineprint)
                    .font(.footnote).foregroundStyle(DeskTheme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)

                Button("Already have Desk on another device?") { showLink = true }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(20)
        }
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await billing.refresh() }
        .onChange(of: billing.entitlement.active) { _, active in if active { dismiss() } }
        .sheet(isPresented: $showLink) { RedeemCodeSheet().presentationDetents([.medium, .large]) }
        .sheet(item: $billing.checkoutURL, onDismiss: { Task { await billing.confirmPurchase() } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
    }

    private var annualSavings: Int {
        guard let a = pricing.price(.annual), let m = pricing.price(.monthly) else { return 0 }
        return BillingMath.annualSavings(annualCents: a.sale_cents, monthlyCents: m.amount_cents)
    }

    private var continueTitle: String {
        if trialDays > 0 { return "Start \(trialDays)-day free trial" }
        guard let p = pricing.price(selected) else { return "Continue" }
        return "Continue — \(BillingMath.money(p.sale_cents))"
    }

    private var fineprint: String {
        guard let p = pricing.price(selected) else { return "" }
        switch selected {
        case .day:
            return "One payment of \(BillingMath.money(p.sale_cents)). Unlimited use for 24 hours. Doesn't renew."
        default:
            let first = p.onSale ? "\(BillingMath.money(p.sale_cents)) for the first \(selected.unit), then \(BillingMath.money(p.amount_cents))/\(selected.unit)"
                : "\(BillingMath.money(p.amount_cents))/\(selected.unit)"
            let lead = trialDays > 0 ? "Free for \(trialDays) days, then \(first)." : "\(first)."
            return lead + " Cancel any time in Your plan."
        }
    }
}

struct PromoBanner: View {
    let promo: Promo
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "tag.fill").font(.title3).foregroundStyle(.black)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(promo.label): \(promo.percent_off)% off subscriptions").font(.headline).foregroundStyle(.black)
                Text(endsText).font(.subheadline).foregroundStyle(.black.opacity(0.7))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(DeskTheme.warning, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var endsText: String {
        guard let d = promo.endsDate else { return "Limited time. No code needed." }
        return "Ends \(d.formatted(.dateTime.month(.wide).day())). No code needed."
    }
}

struct PlanCard: View {
    let plan: BillingPlan
    let price: PlanPrice?
    let selected: Bool
    let savings: Int
    let trialDays: Int
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.title2).foregroundStyle(selected ? DeskTheme.accent : DeskTheme.textTertiary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(plan.title).font(.headline)
                        if plan == .annual {
                            Text("Most popular").font(.caption.weight(.bold)).foregroundStyle(.black)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Color.white, in: Capsule())
                        }
                    }
                    if let price {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if price.onSale {
                                Text(BillingMath.money(price.amount_cents)).strikethrough()
                                    .foregroundStyle(DeskTheme.textTertiary)
                            }
                            Text("\(BillingMath.money(price.sale_cents)) / \(plan.unit)").foregroundStyle(DeskTheme.textPrimary)
                        }
                        .font(.body)
                    }
                    HStack(spacing: 8) {
                        if savings > 0 {
                            Text("Save \(savings)%").font(.subheadline.weight(.semibold)).foregroundStyle(DeskTheme.success)
                        }
                        Text(detail).font(.subheadline).foregroundStyle(DeskTheme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DeskTheme.radius, style: .continuous)
                .stroke(selected ? DeskTheme.accent : DeskTheme.hairline, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(DeskTheme.textPrimary)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var detail: String {
        switch plan {
        case .annual:
            if let p = price { return "Just \(BillingMath.money(p.sale_cents / 12)) a month" + (trialDays > 0 ? " · \(trialDays) days free" : "") }
            return ""
        case .monthly: return trialDays > 0 ? "\(trialDays) days free" : "Cancel any time"
        case .day: return "Pay once, no subscription"
        }
    }
}

/// A ring showing how much of the current plan period is left, with a short number in the middle.
struct PlanRing: View {
    let fraction: Double
    let label: String
    var size: CGFloat = 36
    var color: Color = DeskTheme.accent

    var body: some View {
        ZStack {
            Circle().stroke(DeskTheme.panelRaised, lineWidth: size / 9)
            Circle().trim(from: 0, to: max(0.02, fraction))
                .stroke(color, style: StrokeStyle(lineWidth: size / 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label).font(.system(size: size * 0.34, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.5).lineLimit(1)
                .padding(size / 6)
        }
        .frame(width: size, height: size)
    }
}

/// "Your plan": what you have, how long is left, devices, and the buttons to change it.
struct PlanView: View {
    @ObservedObject private var billing = BillingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false
    @State private var showRedeem = false
    @State private var linkCode: (code: String, expires: Date?)?

    private var e: Entitlement { billing.entitlement }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 16) {
                            PlanRing(fraction: BillingMath.remainingFraction(kind: e.kind, endsAt: e.endsDate),
                                     label: ringLabel, size: 64, color: e.active ? DeskTheme.accent : DeskTheme.danger)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(planTitle).font(.title2.weight(.bold))
                                Text(planSubtitle).font(.subheadline).foregroundStyle(DeskTheme.textSecondary)
                            }
                        }
                        if let end = e.endsDate, e.kind != "free" {
                            UsageBar(title: e.kind == "pass" ? "Pass time left" : (e.kind == "trial" ? "Free trial left" : "This period"),
                                     detail: BillingMath.timeLeft(until: end),
                                     fraction: BillingMath.remainingFraction(kind: e.kind, endsAt: end))
                        }
                    }
                    .deskCard()

                    VStack(alignment: .leading, spacing: 12) {
                        UsageBar(title: "Devices", detail: "Unlimited", fraction: 1, color: DeskTheme.success)
                        Text("Use this plan on every iPhone, iPad and Mac you own. On the other device, tap \u{201C}Already have Desk on another device?\u{201D} and type the code.")
                            .font(.subheadline).foregroundStyle(DeskTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let linkCode {
                            VStack(spacing: 4) {
                                Text(PairCode.format(linkCode.code))
                                    .font(.system(.largeTitle, design: .monospaced, weight: .bold))
                                    .accessibilityLabel("Code \(linkCode.code.map(String.init).joined(separator: " "))")
                                Text("Good for 10 minutes").font(.footnote).foregroundStyle(DeskTheme.textTertiary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        BigButton(title: linkCode == nil ? "Add another device" : "Make a new code", systemImage: "plus.circle.fill") {
                            Task { linkCode = await billing.makeLinkCode() }
                        }
                    }
                    .deskCard()

                    VStack(spacing: 10) {
                        if !e.active || e.kind == "pass" {
                            BigButton(title: e.active ? "Get Unlimited" : "See plans", systemImage: "sparkles", prominent: true) {
                                showPaywall = true
                            }
                        }
                        if e.has_billing {
                            BigButton(title: "Manage billing or cancel", systemImage: "creditcard") {
                                Task { await billing.openManage() }
                            }
                        }
                        BigButton(title: "Use a code from another device", systemImage: "link") { showRedeem = true }
                        BigButton(title: "Refresh", systemImage: "arrow.clockwise") { Task { await billing.refresh(fresh: true) } }
                    }
                }
                .padding(16)
            }
            .background(DeskTheme.background.ignoresSafeArea())
            .navigationTitle("Your plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.frame(minWidth: 44, minHeight: 44) } }
        }
        .preferredColorScheme(.dark)
        .task { await billing.refresh(fresh: true) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showRedeem) { RedeemCodeSheet().presentationDetents([.medium, .large]) }
        .sheet(item: Binding(get: { showPaywall ? nil : billing.checkoutURL }, set: { billing.checkoutURL = $0 }),
               onDismiss: { Task { await billing.refresh(fresh: true) } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
    }

    private var ringLabel: String {
        guard e.active else { return "0" }
        if e.kind == "free" { return "∞" }
        guard let end = e.endsDate else { return "∞" }
        let s = end.timeIntervalSinceNow
        return s >= 86_400 ? "\(Int(s / 86_400))d" : "\(max(1, Int(s / 3_600)))h"
    }

    private var planTitle: String {
        switch e.kind {
        case "trial": return "Free trial"
        case "subscription": return e.plan == "annual" ? "Unlimited, yearly" : "Unlimited, monthly"
        case "pass": return "24-hour pass"
        case "free": return "Desk is free right now"
        default: return "No plan yet"
        }
    }

    private var planSubtitle: String {
        switch e.kind {
        case "trial": return "Everything included. You won't be charged until it ends, and you can cancel before."
        case "subscription":
            if let d = e.endsDate { return e.status == "past_due" ? "Payment needs attention" : "Renews \(d.formatted(date: .abbreviated, time: .omitted))" }
            return "Active"
        case "pass": return "Unlimited use until the timer runs out."
        case "free": return "Enjoy every feature."
        default: return "Start a free trial or get a 24-hour pass to connect."
        }
    }
}

struct UsageBar: View {
    let title: String
    let detail: String
    let fraction: Double
    var color: Color = DeskTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                Text(detail).font(.subheadline).foregroundStyle(DeskTheme.textSecondary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(DeskTheme.panelRaised)
                    Capsule().fill(color).frame(width: max(8, g.size.width * fraction))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(detail)")
    }
}

/// Large, full-width button used across onboarding and plan screens.
struct BigButton: View {
    let title: String
    var systemImage: String? = nil
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
                Text(title).multilineTextAlignment(.center)
            }
            .font(.headline)
            .foregroundStyle(prominent ? Color.black : DeskTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .background(prominent ? Color.white : DeskTheme.panelRaised, in: Capsule())
        }
    }
}

/// Type the 6-digit code from another device to share its plan.
struct RedeemCodeSheet: View {
    @ObservedObject private var billing = BillingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text("Use your plan here").font(.title2.weight(.bold)).padding(.top, 24)
            Text("On a device that already has Desk, open Your plan and tap Add another device. Type the code it shows.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            TextField("000 000", text: $code)
                .keyboardType(.numberPad)
                .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
                .multilineTextAlignment(.center)
                .focused($focused)
                .frame(minHeight: 64)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityLabel("Six digit code")
            BigButton(title: billing.busy ? "Linking…" : "Link this device", prominent: true) {
                Task { if await billing.redeemLinkCode(code.filter(\.isNumber)) { dismiss() } }
            }
            .disabled(code.filter(\.isNumber).count != 6)
            .opacity(code.filter(\.isNumber).count == 6 ? 1 : 0.5)
            Spacer()
        }
        .padding(.horizontal, 24)
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { focused = true }
    }
}
