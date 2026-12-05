import Foundation

/// Desk Unlimited pricing and entitlement, as returned by the desk-api server.
/// Plain value types so the rules (prices, savings, offline grace) are unit tested on macOS.
public enum BillingPlan: String, Codable, CaseIterable, Identifiable {
    case annual, monthly, day
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .annual: return "Yearly"
        case .monthly: return "Monthly"
        case .day: return "24-hour pass"
        }
    }

    public var unit: String {
        switch self {
        case .annual: return "year"
        case .monthly: return "month"
        case .day: return "24 hours"
        }
    }

    public var isSubscription: Bool { self != .day }
}

public struct PlanPrice: Codable, Equatable {
    public let plan: String
    public let amount_cents: Int
    public let sale_cents: Int
    public let interval: String?
    public init(plan: String, amount_cents: Int, sale_cents: Int, interval: String?) {
        self.plan = plan; self.amount_cents = amount_cents; self.sale_cents = sale_cents; self.interval = interval
    }
    public var onSale: Bool { sale_cents < amount_cents }
}

public struct Promo: Codable, Equatable {
    public let label: String
    public let percent_off: Int
    public let ends_at: String
    public init(label: String, percent_off: Int, ends_at: String) {
        self.label = label; self.percent_off = percent_off; self.ends_at = ends_at
    }
    public var endsDate: Date? { BillingMath.parseDate(ends_at) }
}

/// The free plan's daily allowance.
public struct FreeAllowance: Codable, Equatable {
    public let remoteMinutes: Int
    public let emma: Int
    public init(remoteMinutes: Int, emma: Int) { self.remoteMinutes = remoteMinutes; self.emma = emma }
    public static let standard = FreeAllowance(remoteMinutes: 30, emma: 10)
}

public struct Pricing: Codable, Equatable {
    public let plans: [PlanPrice]
    public let trial_days: Int
    public let promo: Promo?
    public let billing_enabled: Bool?
    public let free: FreeAllowance?
    public init(plans: [PlanPrice], trial_days: Int, promo: Promo?, billing_enabled: Bool?, free: FreeAllowance? = .standard) {
        self.plans = plans; self.trial_days = trial_days; self.promo = promo; self.billing_enabled = billing_enabled
        self.free = free
    }
    public var allowance: FreeAllowance { free ?? .standard }

    public func price(_ p: BillingPlan) -> PlanPrice? { plans.first { $0.plan == p.rawValue } }

    /// Offline fallback, matching the server's list prices.
    public static let fallback = Pricing(plans: [
        PlanPrice(plan: "annual", amount_cents: 999, sale_cents: 999, interval: "year"),
        PlanPrice(plan: "monthly", amount_cents: 299, sale_cents: 299, interval: "month"),
        PlanPrice(plan: "day", amount_cents: 99, sale_cents: 99, interval: nil),
    ], trial_days: 3, promo: nil, billing_enabled: true)
}

/// Today's use of the free plan, from the server. `unlimited` when a plan or pass is on.
public struct Usage: Codable, Equatable {
    public let unlimited: Bool
    public let remote_used: Int
    public let remote_limit: Int
    public let emma_used: Int
    public let emma_limit: Int
    public let resets_at: String
    public init(unlimited: Bool, remote_used: Int, remote_limit: Int, emma_used: Int, emma_limit: Int, resets_at: String) {
        self.unlimited = unlimited; self.remote_used = remote_used; self.remote_limit = remote_limit
        self.emma_used = emma_used; self.emma_limit = emma_limit; self.resets_at = resets_at
    }
    public static func fresh(_ a: FreeAllowance = .standard) -> Usage {
        Usage(unlimited: false, remote_used: 0, remote_limit: a.remoteMinutes, emma_used: 0, emma_limit: a.emma,
              resets_at: BillingMath.iso(BillingMath.nextUTCMidnight()))
    }
    public var resetsDate: Date? { BillingMath.parseDate(resets_at) }
    public var remoteLeft: Int { max(0, remote_limit - remote_used) }
    public var emmaLeft: Int { max(0, emma_limit - emma_used) }
    public var remoteFraction: Double { remote_limit > 0 ? min(1, Double(remote_used) / Double(remote_limit)) : 0 }
    public var emmaFraction: Double { emma_limit > 0 ? min(1, Double(emma_used) / Double(emma_limit)) : 0 }
    /// The fuller of the two allowances, 0...100, for the ring.
    public var percentUsed: Int { Int((max(remoteFraction, emmaFraction) * 100).rounded()) }

    /// After the reset time passes the counters start again, even before the server is asked.
    public func current(now: Date = Date()) -> Usage {
        guard let r = resetsDate, r <= now else { return self }
        return Usage(unlimited: unlimited, remote_used: 0, remote_limit: remote_limit, emma_used: 0, emma_limit: emma_limit,
                     resets_at: BillingMath.iso(BillingMath.nextUTCMidnight(after: now)))
    }
}

/// The card Stripe keeps on file, and the pay-as-you-go switch.
public struct CardInfo: Codable, Equatable {
    public let brand: String?
    public let last4: String?
    public let exp: String?
    public let auto_pass: Bool
    public init(brand: String?, last4: String?, exp: String?, auto_pass: Bool) {
        self.brand = brand; self.last4 = last4; self.exp = exp; self.auto_pass = auto_pass
    }
    public static let none = CardInfo(brand: nil, last4: nil, exp: nil, auto_pass: false)
    public var saved: Bool { !(last4 ?? "").isEmpty }
    /// "Visa •••• 4242"
    public var label: String {
        guard let last4, saved else { return "No card saved" }
        let b = (brand ?? "card")
        let name = ["visa": "Visa", "mastercard": "Mastercard", "amex": "Amex", "discover": "Discover"][b.lowercased()] ?? b.capitalized
        return "\(name) •••• \(last4)"
    }
}

public struct Entitlement: Codable, Equatable {
    /// none | trial | subscription | pass | free
    public let active: Bool
    public let kind: String
    public let plan: String?
    public let status: String?
    public let ends_at: String?
    public let pass_expires_at: String?
    public let trial_available: Bool
    public let email: String?
    public let has_billing: Bool
    public init(active: Bool, kind: String, plan: String?, status: String?, ends_at: String?, pass_expires_at: String?,
                trial_available: Bool, email: String?, has_billing: Bool) {
        self.active = active; self.kind = kind; self.plan = plan; self.status = status; self.ends_at = ends_at
        self.pass_expires_at = pass_expires_at; self.trial_available = trial_available; self.email = email
        self.has_billing = has_billing
    }

    public static let none = Entitlement(active: false, kind: "none", plan: nil, status: nil, ends_at: nil,
                                         pass_expires_at: nil, trial_available: true, email: nil, has_billing: false)
    public var endsDate: Date? { ends_at.flatMap(BillingMath.parseDate) }
}

public enum BillingMath {
    /// How long a cached "active" answer is trusted when the server can't be reached.
    public static let offlineGrace: TimeInterval = 3 * 86_400

    public static func iso(_ d: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: d)
    }

    public static func nextUTCMidnight(after now: Date = Date()) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let start = cal.startOfDay(for: now)
        return cal.date(byAdding: .day, value: 1, to: start)!
    }

    /// Free accounts can connect while today's remote minutes last; paid ones per `canConnect`.
    public static func canConnect(_ e: Entitlement, usage: Usage?, checkedAt: Date?, now: Date = Date()) -> Bool {
        if canConnect(e, checkedAt: checkedAt, now: now) { return true }
        guard let u = usage?.current(now: now) else { return true }
        return u.remoteLeft > 0
    }

    public static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// "$4.99", "$30" style.
    public static func money(_ cents: Int) -> String {
        if cents % 100 == 0 { return "$\(cents / 100)" }
        return String(format: "$%d.%02d", cents / 100, cents % 100)
    }

    /// Percent saved by paying yearly instead of twelve months, using what the buyer pays today.
    public static func annualSavings(annualCents: Int, monthlyCents: Int) -> Int {
        let twelve = monthlyCents * 12
        guard twelve > 0, annualCents < twelve else { return 0 }
        return Int((Double(twelve - annualCents) / Double(twelve) * 100).rounded())
    }

    /// Whether Desk may connect, given the last server answer and when it was fetched.
    public static func canConnect(_ e: Entitlement, checkedAt: Date?, now: Date = Date()) -> Bool {
        guard e.active else { return false }
        if e.kind == "free" { return true }
        // Server answers are authoritative while fresh; past that, keep working offline for a grace period.
        if let ends = e.endsDate, e.kind == "pass", ends < now { return false }
        guard let checkedAt else { return false }
        if now.timeIntervalSince(checkedAt) < offlineGrace { return true }
        if let ends = e.endsDate { return ends > now }
        return false
    }

    /// 0...1 for the ring: share of the current period that is left.
    public static func remainingFraction(kind: String, endsAt: Date?, now: Date = Date()) -> Double {
        guard let endsAt else { return kind == "none" ? 0 : 1 }
        let total: TimeInterval
        switch kind {
        case "pass": total = 86_400
        case "trial": total = 3 * 86_400
        default: total = 31 * 86_400
        }
        return min(1, max(0, endsAt.timeIntervalSince(now) / total))
    }

    /// The words in Home's usage pill, and how full its little ring is (0...1, share left).
    public struct UsageSummary: Equatable {
        public let text: String
        public let fraction: Double
        /// Out of free time with no plan: the pill turns red.
        public let isOut: Bool
        public init(text: String, fraction: Double, isOut: Bool) {
            self.text = text; self.fraction = fraction; self.isOut = isOut
        }
    }

    /// "12 min left" on the free plan, "Trial · 3 days" (or hours under a day), "Pass · 5h", "Unlimited",
    /// or "Out of time" when nothing is left. `unlimited` and `canConnect` are BillingStore's answers.
    public static func usageSummary(entitlement e: Entitlement, usage: Usage, unlimited: Bool, canConnect: Bool,
                                    now: Date = Date()) -> UsageSummary {
        guard canConnect else { return UsageSummary(text: "Out of time", fraction: 0, isOut: true) }
        guard unlimited else {
            let u = usage.current(now: now)
            return UsageSummary(text: "\(u.remoteLeft) min left", fraction: 1 - u.remoteFraction, isOut: false)
        }
        let fraction = remainingFraction(kind: e.kind, endsAt: e.endsDate, now: now)
        switch e.kind {
        case "trial":
            guard let end = e.endsDate else { return UsageSummary(text: "Trial", fraction: fraction, isOut: false) }
            let s = max(0, end.timeIntervalSince(now))
            if s >= 86_400 {
                let days = Int(s / 86_400)
                return UsageSummary(text: "Trial · \(days) \(days == 1 ? "day" : "days")", fraction: fraction, isOut: false)
            }
            return UsageSummary(text: "Trial · \(hoursLeft(s))h", fraction: fraction, isOut: false)
        case "pass":
            guard let end = e.endsDate else { return UsageSummary(text: "Pass", fraction: fraction, isOut: false) }
            return UsageSummary(text: "Pass · \(hoursLeft(max(0, end.timeIntervalSince(now))))h", fraction: fraction, isOut: false)
        default:
            return UsageSummary(text: "Unlimited", fraction: 1, isOut: false)
        }
    }

    /// Whole hours left, rounded up so a running pass never reads "0h".
    private static func hoursLeft(_ seconds: TimeInterval) -> Int {
        max(1, Int((seconds / 3_600).rounded(.up)))
    }

    /// "3 days left", "5 hours left", "40 minutes left".
    public static func timeLeft(until end: Date, now: Date = Date()) -> String {
        let s = end.timeIntervalSince(now)
        if s <= 0 { return "Ended" }
        let days = Int(s / 86_400), hours = Int(s / 3_600), mins = max(1, Int(s / 60))
        if days >= 2 { return "\(days) days left" }
        if hours >= 2 { return "\(hours) hours left" }
        return mins >= 60 ? "1 hour left" : "\(mins) minutes left"
    }
}
