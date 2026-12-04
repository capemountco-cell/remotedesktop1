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

public struct Pricing: Codable, Equatable {
    public let plans: [PlanPrice]
    public let trial_days: Int
    public let promo: Promo?
    public let billing_enabled: Bool?
    public init(plans: [PlanPrice], trial_days: Int, promo: Promo?, billing_enabled: Bool?) {
        self.plans = plans; self.trial_days = trial_days; self.promo = promo; self.billing_enabled = billing_enabled
    }

    public func price(_ p: BillingPlan) -> PlanPrice? { plans.first { $0.plan == p.rawValue } }

    /// Offline fallback, matching the server's list prices.
    public static let fallback = Pricing(plans: [
        PlanPrice(plan: "annual", amount_cents: 2999, sale_cents: 2999, interval: "year"),
        PlanPrice(plan: "monthly", amount_cents: 499, sale_cents: 499, interval: "month"),
        PlanPrice(plan: "day", amount_cents: 99, sale_cents: 99, interval: nil),
    ], trial_days: 4, promo: nil, billing_enabled: true)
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
        case "trial": total = 4 * 86_400
        default: total = 31 * 86_400
        }
        return min(1, max(0, endsAt.timeIntervalSince(now) / total))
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
