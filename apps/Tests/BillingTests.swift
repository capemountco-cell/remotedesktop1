import XCTest
import CoreGraphics

final class BillingTests: XCTestCase {
    private func ent(_ kind: String, active: Bool = true, ends: Date? = nil) -> Entitlement {
        let f = ISO8601DateFormatter()
        return Entitlement(active: active, kind: kind, plan: nil, status: nil, ends_at: ends.map { f.string(from: $0) },
                           pass_expires_at: nil, trial_available: false, email: nil, has_billing: true)
    }

    func testMoneyFormatting() {
        XCTAssertEqual(BillingMath.money(499), "$4.99")
        XCTAssertEqual(BillingMath.money(2999), "$29.99")
        XCTAssertEqual(BillingMath.money(99), "$0.99")
        XCTAssertEqual(BillingMath.money(1500), "$15")
        XCTAssertEqual(BillingMath.money(250), "$2.50")
    }

    func testAnnualSavings() {
        // $29.99/yr vs 12 × $4.99 = $59.88 → 50% saved.
        XCTAssertEqual(BillingMath.annualSavings(annualCents: 2999, monthlyCents: 499), 50)
        // Black Friday: $15 vs $59.88 → 75%.
        XCTAssertEqual(BillingMath.annualSavings(annualCents: 1500, monthlyCents: 499), 75)
        XCTAssertEqual(BillingMath.annualSavings(annualCents: 7000, monthlyCents: 499), 0)
    }

    func testCanConnectRules() {
        let now = Date()
        XCTAssertFalse(BillingMath.canConnect(.none, checkedAt: now, now: now))
        XCTAssertTrue(BillingMath.canConnect(ent("free"), checkedAt: nil, now: now))
        XCTAssertTrue(BillingMath.canConnect(ent("subscription", ends: now.addingTimeInterval(86_400 * 20)), checkedAt: now, now: now))
        // Offline for a week, subscription period still running: keep working.
        XCTAssertTrue(BillingMath.canConnect(ent("subscription", ends: now.addingTimeInterval(86_400)),
                                             checkedAt: now.addingTimeInterval(-7 * 86_400), now: now))
        // Offline past the grace period and past the period end: stop.
        XCTAssertFalse(BillingMath.canConnect(ent("subscription", ends: now.addingTimeInterval(-86_400)),
                                              checkedAt: now.addingTimeInterval(-7 * 86_400), now: now))
        // A pass stops at its end time even when the cache is fresh.
        XCTAssertFalse(BillingMath.canConnect(ent("pass", ends: now.addingTimeInterval(-60)), checkedAt: now, now: now))
        XCTAssertTrue(BillingMath.canConnect(ent("pass", ends: now.addingTimeInterval(3_600)), checkedAt: now, now: now))
        // Never checked with the server: no.
        XCTAssertFalse(BillingMath.canConnect(ent("trial", ends: now.addingTimeInterval(86_400)), checkedAt: nil, now: now))
    }

    func testRemainingAndTimeLeft() {
        let now = Date()
        XCTAssertEqual(BillingMath.remainingFraction(kind: "pass", endsAt: now.addingTimeInterval(43_200), now: now), 0.5, accuracy: 0.001)
        XCTAssertEqual(BillingMath.remainingFraction(kind: "none", endsAt: nil, now: now), 0)
        XCTAssertEqual(BillingMath.timeLeft(until: now.addingTimeInterval(3 * 86_400 + 60), now: now), "3 days left")
        XCTAssertEqual(BillingMath.timeLeft(until: now.addingTimeInterval(5 * 3_600 + 60), now: now), "5 hours left")
        XCTAssertEqual(BillingMath.timeLeft(until: now.addingTimeInterval(40 * 60 + 5), now: now), "40 minutes left")
        XCTAssertEqual(BillingMath.timeLeft(until: now.addingTimeInterval(-5), now: now), "Ended")
    }

    func testDecodesServerPricing() throws {
        let json = """
        {"plans":[{"plan":"annual","amount_cents":2999,"sale_cents":1500,"interval":"year"},
                  {"plan":"monthly","amount_cents":499,"sale_cents":250,"interval":"month"},
                  {"plan":"day","amount_cents":99,"sale_cents":99,"interval":null}],
         "trial_days":4,"promo":{"label":"Black Friday","percent_off":50,"ends_at":"2026-12-08T07:59:59+00:00"},
         "billing_enabled":true}
        """
        let p = try JSONDecoder().decode(Pricing.self, from: Data(json.utf8))
        XCTAssertEqual(p.price(.annual)?.sale_cents, 1500)
        XCTAssertTrue(p.price(.monthly)!.onSale)
        XCTAssertFalse(p.price(.day)!.onSale)
        XCTAssertNotNil(p.promo?.endsDate)
        XCTAssertEqual(p.trial_days, 4)
    }

    func testPhoneDisplaySizeFollowsOrientation() {
        let phone = CGSize(width: 1179, height: 2556)
        let l = PhoneDisplayMath.size(nativePortrait: phone, landscape: true)
        XCTAssertEqual(l.width, 2556); XCTAssertEqual(l.height, 1178)
        let p = PhoneDisplayMath.size(nativePortrait: phone, landscape: false)
        XCTAssertEqual(p.width, 1178); XCTAssertEqual(p.height, 1840)
        let fitted = PhoneDisplayMath.size(nativePortrait: phone, landscape: false, portraitArea: CGSize(width: 381, height: 606), scale: 3)
        XCTAssertEqual(fitted.width, 1142); XCTAssertEqual(fitted.height, 1818)
        XCTAssertGreaterThanOrEqual(PhoneDisplayMath.size(nativePortrait: CGSize(width: 100, height: 200), landscape: false).height, 640)
    }

    func testNewPricesAndTrial() {
        let p = Pricing.fallback
        XCTAssertEqual(p.price(.annual)?.amount_cents, 999)
        XCTAssertEqual(p.price(.monthly)?.amount_cents, 299)
        XCTAssertEqual(p.price(.day)?.amount_cents, 99)
        XCTAssertEqual(p.trial_days, 3)
        // $9.99/yr vs 12 × $2.99 = $35.88 → 72% saved.
        XCTAssertEqual(BillingMath.annualSavings(annualCents: 999, monthlyCents: 299), 72)
    }

    func testFreePlanAllowsConnectingUntilMinutesRunOut() {
        let now = Date()
        let later = BillingMath.iso(now.addingTimeInterval(3_600))
        let some = Usage(unlimited: false, remote_used: 12, remote_limit: 30, emma_used: 10, emma_limit: 10, resets_at: later)
        let spent = Usage(unlimited: false, remote_used: 30, remote_limit: 30, emma_used: 2, emma_limit: 10, resets_at: later)
        XCTAssertTrue(BillingMath.canConnect(.none, usage: some, checkedAt: now, now: now))
        XCTAssertFalse(BillingMath.canConnect(.none, usage: spent, checkedAt: now, now: now))
        XCTAssertEqual(some.remoteLeft, 18)
        XCTAssertEqual(some.emmaLeft, 0)
        XCTAssertEqual(some.percentUsed, 100)
        XCTAssertEqual(spent.percentUsed, 100)
        // A plan beats an empty allowance.
        XCTAssertTrue(BillingMath.canConnect(ent("pass", ends: now.addingTimeInterval(3_600)), usage: spent, checkedAt: now, now: now))
    }

    func testUsageResetsAfterMidnight() {
        let now = Date()
        let u = Usage(unlimited: false, remote_used: 30, remote_limit: 30, emma_used: 7, emma_limit: 10,
                      resets_at: BillingMath.iso(now.addingTimeInterval(-60)))
        let c = u.current(now: now)
        XCTAssertEqual(c.remote_used, 0)
        XCTAssertEqual(c.emma_used, 0)
        XCTAssertGreaterThan(c.resetsDate!, now)
        XCTAssertTrue(BillingMath.canConnect(.none, usage: u, checkedAt: now, now: now))
    }

    func testCardLabel() throws {
        let c = try JSONDecoder().decode(CardInfo.self, from: Data(#"{"brand":"visa","last4":"4242","exp":"08/28","auto_pass":true}"#.utf8))
        XCTAssertEqual(c.label, "Visa •••• 4242")
        XCTAssertTrue(c.saved)
        XCTAssertFalse(CardInfo.none.saved)
        XCTAssertEqual(CardInfo.none.label, "No card saved")
    }

    func testUsageSummaryWords() {
        let now = Date()
        let usage = Usage(unlimited: false, remote_used: 18, remote_limit: 30, emma_used: 0, emma_limit: 10,
                          resets_at: BillingMath.iso(now.addingTimeInterval(3_600)))
        let free = BillingMath.usageSummary(entitlement: .none, usage: usage, unlimited: false, canConnect: true, now: now)
        XCTAssertEqual(free.text, "12 min left")
        XCTAssertFalse(free.isOut)
        XCTAssertEqual(free.fraction, 0.4, accuracy: 0.001)

        let out = BillingMath.usageSummary(entitlement: .none, usage: usage, unlimited: false, canConnect: false, now: now)
        XCTAssertEqual(out.text, "Out of time")
        XCTAssertTrue(out.isOut)

        let trial = ent("trial", ends: now.addingTimeInterval(2 * 86_400 + 3_600))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: trial, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Trial · 2 days")
        let trialOneDay = ent("trial", ends: now.addingTimeInterval(86_400 + 60))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: trialOneDay, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Trial · 1 day")
        let trialHours = ent("trial", ends: now.addingTimeInterval(5 * 3_600 - 60))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: trialHours, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Trial · 5h")

        let pass = ent("pass", ends: now.addingTimeInterval(86_400 - 30))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: pass, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Pass · 24h")
        let passEnding = ent("pass", ends: now.addingTimeInterval(120))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: passEnding, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Pass · 1h")

        let sub = ent("subscription", ends: now.addingTimeInterval(20 * 86_400))
        XCTAssertEqual(BillingMath.usageSummary(entitlement: sub, usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Unlimited")
        XCTAssertEqual(BillingMath.usageSummary(entitlement: ent("free"), usage: usage, unlimited: true, canConnect: true, now: now).text,
                       "Unlimited")
    }
}
