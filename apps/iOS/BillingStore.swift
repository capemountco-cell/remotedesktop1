import Foundation
import SwiftUI
import SafariServices

/// The iPhone's Desk account: an anonymous account token in the Keychain, the last entitlement answer,
/// and the Stripe Checkout round trip. Payment details never touch the app; Stripe hosts the page.
@MainActor
final class BillingStore: ObservableObject {
    static let shared = BillingStore()

    @Published private(set) var entitlement: Entitlement
    @Published private(set) var pricing: Pricing
    @Published private(set) var checkedAt: Date?
    @Published var checkoutURL: IdentifiableURL?
    @Published var busy = false
    @Published var message: String?

    private let tokenAccount = "desk-account-token"
    private let cacheKey = "billing.cache.v1"

    private struct Cache: Codable { var entitlement: Entitlement; var pricing: Pricing; var checkedAt: Date? }

    init() {
        if let d = UserDefaults.standard.data(forKey: cacheKey), let c = try? JSONDecoder().decode(Cache.self, from: d) {
            entitlement = c.entitlement; pricing = c.pricing; checkedAt = c.checkedAt
        } else {
            entitlement = .none; pricing = .fallback; checkedAt = nil
        }
    }

    var canConnect: Bool { BillingMath.canConnect(entitlement, checkedAt: checkedAt) }
    var billingEnabled: Bool { pricing.billing_enabled ?? true }

    private var token: String? {
        Keychain.get(tokenAccount).flatMap { String(data: $0, encoding: .utf8) }
    }

    private struct AccountResponse: Decodable { let account_id: String; let token: String }
    private struct EntitlementResponse: Decodable { let entitlement: Entitlement; let pricing: Pricing }
    private struct URLResponse: Decodable { let url: String }
    private struct CodeResponse: Decodable { let code: String; let expires_at: String }

    private func ensureToken() async throws -> String {
        if let t = token { return t }
        let r = try await DeskAPI.shared.call(["action": "account_create", "device_name": DeviceIdentity.name],
                                              as: AccountResponse.self)
        Keychain.set(Data(r.token.utf8), for: tokenAccount)
        return r.token
    }

    private func persist() {
        let c = Cache(entitlement: entitlement, pricing: pricing, checkedAt: checkedAt)
        if let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: cacheKey) }
    }

    /// Refreshes from the server. `fresh` asks the server to re-check Stripe right now (after a purchase).
    func refresh(fresh: Bool = false) async {
        do {
            let t = try await ensureToken()
            let r = try await DeskAPI.shared.call(["action": "entitlement", "token": t, "fresh": fresh],
                                                  as: EntitlementResponse.self, timeout: 25)
            entitlement = r.entitlement
            pricing = r.pricing
            checkedAt = Date()
            persist()
        } catch let e as DeskAPI.APIError where e.code == "unauthorized" {
            Keychain.delete(tokenAccount) // account vanished server-side; start over next time
        } catch {
            // Offline: keep the cached answer (BillingMath applies the grace period).
        }
    }

    /// After Stripe Checkout: the webhook-free server sees the purchase within a few seconds.
    func confirmPurchase() async {
        for delay in [0, 2, 3, 5, 8] {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            await refresh(fresh: true)
            if entitlement.active { message = welcomeMessage; return }
        }
    }

    private var welcomeMessage: String {
        switch entitlement.kind {
        case "trial": return "Your free trial has started. Enjoy Desk!"
        case "pass": return "Your 24-hour pass is on. Enjoy Desk!"
        default: return "Thank you! Desk Unlimited is on."
        }
    }

    func startCheckout(_ plan: BillingPlan) async {
        busy = true
        defer { busy = false }
        do {
            let t = try await ensureToken()
            let r = try await DeskAPI.shared.call(["action": "checkout", "token": t, "plan": plan.rawValue],
                                                  as: URLResponse.self)
            if let u = URL(string: r.url) { checkoutURL = IdentifiableURL(url: u) }
        } catch let e as DeskAPI.APIError where e.code == "billing_not_configured" {
            message = "Good news: Desk is free right now. Nothing to buy."
            await refresh(fresh: true)
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? "Couldn't open checkout. Check your internet and try again."
        }
    }

    func openManage() async {
        busy = true
        defer { busy = false }
        do {
            let t = try await ensureToken()
            let r = try await DeskAPI.shared.call(["action": "portal", "token": t], as: URLResponse.self)
            if let u = URL(string: r.url) { checkoutURL = IdentifiableURL(url: u) }
        } catch {
            message = "Couldn't open billing. Try again in a moment."
        }
    }

    /// A 6-digit code another iPhone or iPad types in to share this subscription (unlimited devices).
    func makeLinkCode() async -> (code: String, expires: Date?)? {
        do {
            let t = try await ensureToken()
            let r = try await DeskAPI.shared.call(["action": "link_code_create", "token": t], as: CodeResponse.self)
            return (r.code, BillingMath.parseDate(r.expires_at))
        } catch {
            message = "Couldn't make a code. Check your internet and try again."
            return nil
        }
    }

    /// Joins the account that made `code`. Returns true when this device now shares that plan.
    func redeemLinkCode(_ code: String) async -> Bool {
        do {
            let r = try await DeskAPI.shared.call(["action": "link_code_redeem", "code": code,
                                                   "device_id": DeviceIdentity.id, "device_name": DeviceIdentity.name],
                                                  as: AccountResponse.self)
            Keychain.set(Data(r.token.utf8), for: tokenAccount)
            await refresh(fresh: true)
            message = entitlement.active ? "This device is now on your plan." : "Linked. That account doesn't have a plan yet."
            return true
        } catch let e as DeskAPI.APIError where e.code == "code_not_found" {
            message = "That code didn't work. Codes last 10 minutes; make a new one and try again."
        } catch {
            message = "Couldn't link right now. Try again in a moment."
        }
        return false
    }
}

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

/// Stripe's hosted checkout inside the app.
struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.preferredControlTintColor = UIColor(DeskTheme.accent)
        vc.dismissButtonStyle = .close
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
