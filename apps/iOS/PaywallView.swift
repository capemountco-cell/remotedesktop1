import SwiftUI

/// "Unlimited Desk": three plans as selectable rows, one big Continue button, and "Not now".
/// Shown once on first launch, whenever a free limit runs out, and from Usage and Settings.
struct PaywallView: View {
    @ObservedObject private var billing = BillingStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var selected: BillingPlan = .annual
    @State private var showLink = false
    @State private var didPreselect = false
    var reason: String? = nil
    /// Why the paywall is up. `freeTimeUpInSession`: the free minutes ran out during a session, which ends if this closes.
    var context: Context = .standard

    enum Context { case standard, freeTimeUpInSession }

    private var endsSession: Bool { context == .freeTimeUpInSession }

    private var pricing: Pricing { billing.pricing }
    private var free: FreeAllowance { pricing.allowance }
    private var trialDays: Int { billing.entitlement.trial_available && selected.isSubscription ? pricing.trial_days : 0 }
    private var anyTrial: Int { billing.entitlement.trial_available ? pricing.trial_days : 0 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                DeskIconButton(systemImage: "xmark", label: "Close") { dismiss() }
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 14)

            ScrollView {
                VStack(spacing: 0) {
                    Text(title)
                        .font(.system(size: 34, weight: .light))
                        .tracking(-0.8)
                        .foregroundStyle(DeskTheme.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 14)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.system(size: 15)).foregroundStyle(DeskTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8).padding(.horizontal, 12)

                    if let promo = pricing.promo { PromoBanner(promo: promo).padding(.top, 16) }

                    VStack(spacing: 10) {
                        ForEach(BillingPlan.allCases) { plan in
                            PlanCard(plan: plan, price: pricing.price(plan), selected: selected == plan,
                                     savings: plan == .annual ? annualSavings : 0,
                                     trialDays: billing.entitlement.trial_available && plan.isSubscription ? pricing.trial_days : 0) {
                                selected = plan
                            }
                        }
                    }
                    .padding(.top, 22)

                    HStack(alignment: .top, spacing: 12) {
                        DeskDot(DeskTheme.dotBlue).padding(.top, 4)
                        Text("Free plan: \(free.remoteMinutes) minutes of remote control and \(free.emma) Emma messages a day. Your card is saved with Stripe so plans renew on their own. Cancel anytime in Settings.")
                            .font(.system(size: 13))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(DeskTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .deskCard(padding: 14)
                    .padding(.top, 14)

                    Button("Already have Desk on another device?") { showLink = true }
                        .font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                        .frame(minHeight: 44)
                        .padding(.top, 6)
                }
                .padding(.horizontal, 16)
            }

            VStack(spacing: 6) {
                Text(fineprint)
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 6)
                Button {
                    Task {
                        if selected == .day { await billing.buyPass() } else { await billing.startCheckout(selected) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if billing.busy { ProgressView().tint(DeskTheme.background) }
                        Text(continueTitle).font(.system(size: 17, weight: .semibold))
                    }
                    .foregroundStyle(DeskTheme.background)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(DeskTheme.textPrimary, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(billing.busy)
                .accessibilityHint(selected == .day && billing.card.saved ? "Charges your saved card" : "Opens a secure Stripe payment page")
                Button(endsSession ? "End session" : "Not now") { dismiss() }
                    .font(.system(size: 15, weight: endsSession ? Font.Weight.semibold : Font.Weight.regular))
                    .foregroundStyle(endsSession ? DeskTheme.danger : DeskTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.horizontal, 16).padding(.bottom, 10)
        }
        .background(DeskTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task { await billing.refresh() }
        .onAppear {
            UserDefaults.standard.set(true, forKey: "paywall.seen")
            // Out of free time mid-session: the quickest way to keep going is the 24-hour pass.
            if endsSession && !didPreselect {
                didPreselect = true
                selected = .day
            }
        }
        .onChange(of: billing.entitlement.active) { _, active in if active { dismiss() } }
        .sheet(isPresented: $showLink) { RedeemCodeSheet().presentationDetents([.medium, .large]) }
        .sheet(item: $billing.checkoutURL, onDismiss: { Task { await billing.confirmPurchase() } }) { u in
            SafariView(url: u.url).ignoresSafeArea()
        }
    }

    private var title: String {
        if endsSession { return "Today's free time is up" }
        return reason == nil ? "Unlimited Desk" : "Need more usage?"
    }

    private var subtitle: String {
        if endsSession {
            let u = billing.todayUsage
            return "Your \(u.remote_limit) free minutes come back at \(u.resetClockText). Keep going now with a 24-hour pass or a plan."
        }
        if let reason { return reason + " Pick a plan to keep going." }
        let trial = anyTrial > 0 ? " Try it free for \(anyTrial) days." : ""
        return "Control your Mac and get help from Emma with no daily limits." + trial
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
            let card = billing.card.saved ? " to \(billing.card.label)" : ""
            return "Unlimited for 24 hours. Charged once\(card)."
        default:
            let price = "\(BillingMath.money(p.sale_cents)) a \(selected.unit)"
            return trialDays > 0 ? "\(trialDays) days free, then \(price). Billed by Stripe." : "\(price). Billed by Stripe. Cancel anytime."
        }
    }
}

struct PromoBanner: View {
    let promo: Promo
    var body: some View {
        HStack(spacing: 12) {
            DeskDot(DeskTheme.dotYellow)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(promo.label): \(promo.percent_off)% off subscriptions").font(.headline).foregroundStyle(DeskTheme.textPrimary)
                Text(endsText).font(DeskType.meta).foregroundStyle(DeskTheme.dotYellow)
            }
            Spacer(minLength: 0)
        }
        .deskCard(padding: 14)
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
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(plan.title).font(.system(size: 17, weight: .semibold))
                        if let badge {
                            Text(badge.text).font(DeskType.label)
                                .foregroundStyle(badge.fg)
                                .padding(.horizontal, 9).padding(.vertical, 3)
                                .background(badge.bg, in: Capsule())
                        }
                    }
                    HStack(spacing: 4) {
                        if let price, price.onSale {
                            Text(BillingMath.money(price.amount_cents)).strikethrough()
                        }
                        Text(priceText)
                        if savings > 0 {
                            Text("·")
                            Text("Save \(savings)%").foregroundStyle(DeskTheme.success)
                        }
                    }
                    .font(DeskType.meta).foregroundStyle(DeskTheme.textSecondary)
                }
                Spacer(minLength: 0)
                ZStack {
                    if selected {
                        Circle().fill(DeskTheme.textPrimary)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(DeskTheme.background)
                    } else {
                        Circle().strokeBorder(DeskTheme.hairlineStrong, lineWidth: 2)
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .background(selected ? DeskTheme.panelRaised : DeskTheme.panel,
                        in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous)
                .strokeBorder(selected ? DeskTheme.textPrimary.opacity(0.55) : DeskTheme.hairline, lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(DeskTheme.textPrimary)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var priceText: String {
        guard let p = price else { return "" }
        switch plan {
        case .annual: return "\(BillingMath.money(p.sale_cents)) a year"
        case .monthly: return "\(BillingMath.money(p.sale_cents)) a month"
        case .day: return "\(BillingMath.money(p.sale_cents)) · pay as you go"
        }
    }

    private var badge: (text: String, fg: Color, bg: Color)? {
        switch plan {
        case .annual: return ("Best value", DeskTheme.success, DeskTheme.success.opacity(0.14))
        case .monthly: return trialDays > 0 ? ("\(trialDays) days free", DeskTheme.textSecondary, DeskTheme.panelRaised) : nil
        case .day: return ("No subscription", DeskTheme.textSecondary, DeskTheme.panelRaised)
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
            Text(label).font(.system(size: size * 0.3, weight: .medium, design: .monospaced))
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
                                Text(planTitle).font(.system(size: 24, weight: .light)).tracking(-0.4)
                                    .foregroundStyle(DeskTheme.textPrimary)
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
                                    .font(.system(.largeTitle, design: .monospaced, weight: .medium))
                                    .foregroundStyle(DeskTheme.textPrimary)
                                    .accessibilityLabel("Code \(linkCode.code.map(String.init).joined(separator: " "))")
                                Text("good for 10 minutes").font(DeskType.meta).foregroundStyle(DeskTheme.success)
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
                Text(title).font(.system(size: 14)).foregroundStyle(DeskTheme.textSecondary)
                Spacer()
                Text(detail).font(DeskType.meta).foregroundStyle(DeskTheme.textPrimary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(DeskTheme.panelRaised)
                    Capsule().fill(color).frame(width: max(6, g.size.width * fraction))
                        .shadow(color: color.opacity(0.55), radius: 5)
                }
            }
            .frame(height: 6)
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
            .foregroundStyle(prominent ? DeskTheme.background : DeskTheme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 12)
            .background(prominent ? DeskTheme.textPrimary : DeskTheme.panelRaised, in: Capsule())
            .overlay(Capsule().strokeBorder(prominent ? Color.clear : DeskTheme.hairlineStrong))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
            Text("Use your plan here").font(.system(size: 28, weight: .light)).tracking(-0.5)
                .foregroundStyle(DeskTheme.textPrimary)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Text("On a device that already has Desk, open Your plan and tap Add another device. Type the code it shows.")
                .font(.body).foregroundStyle(DeskTheme.textSecondary).multilineTextAlignment(.center)
            TextField("000 000", text: $code)
                .keyboardType(.numberPad)
                .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
                .multilineTextAlignment(.center)
                .focused($focused)
                .foregroundStyle(DeskTheme.textPrimary)
                .frame(minHeight: 64)
                .background(DeskTheme.panel, in: RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DeskTheme.radiusCard, style: .continuous).strokeBorder(DeskTheme.hairlineStrong))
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
