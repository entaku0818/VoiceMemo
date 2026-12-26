import Dependencies
import RevenueCat
import StoreKit

// Keep the displayed offering and experiment assignment. Only attach a known entry point.
extension PresentedOfferingContext {
    func recordingEntry(_ source: String) -> PresentedOfferingContext {
        guard placementIdentifier == nil, PaywallSource(rawValue: source) != nil else { return self }
        return PresentedOfferingContext(offeringIdentifier: offeringIdentifier,
                                        placementIdentifier: source, targetingContext: targetingContext)
    }
}

struct TrialOrigin: Codable, Equatable {
    let source: String
    let product: String
    let started: Date
    let expiry: Date
    let original: UInt64
    var resolved = false
    // Older records predate the paywall snapshot.
    // swiftlint:disable:next discouraged_optional_collection
    var timing: [String: String]?

    func matches(_ payment: Payment) -> Bool {
        !resolved && payment.original == original && payment.product == product &&
            payment.date > started && payment.date <= expiry.addingTimeInterval(28 * 86400)
    }

    struct Payment {
        let original: UInt64
        let product: String
        let date: Date
        let paidRenewal: Bool
    }

    mutating func resolve(_ payments: [Payment]) -> Bool {
        // A later renewal must never substitute for a skipped/refunded first period.
        guard let first = payments.filter(matches).min(by: { $0.date < $1.date }) else { return false }
        resolved = true
        return first.paidRenewal
    }

    var fields: [String: Any] {
        ["source": source, "entry_source": source, "store_product_id": product,
         "trial_start_day": Int(started.timeIntervalSince1970 / 86400)].merging(timing ?? [:]) { current, _ in current }
    }
}

enum VerifiedPaywallPurchase: Equatable {
    case trial, paid

    init?(price: Decimal?, freeTrial: Bool, isPurchase: Bool) {
        guard isPurchase, let price else { return nil }
        if freeTrial && price == 0 {
            self = .trial
        } else if !freeTrial && price > 0 {
            self = .paid
        } else {
            return nil
        }
    }
}

@MainActor
enum TrialAttribution {
    private static let key = "paywall.trialOrigins.v1"
    private static var origins: [TrialOrigin] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
            return (try? JSONDecoder().decode([TrialOrigin].self, from: data)) ?? []
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }

    static func purchased(id: String, product: String, source: String) async {
        guard #available(iOS 17.2, *), let identifier = UInt64(id),
              PaywallSource(rawValue: source) != nil else { return }
        for await result in StoreKit.Transaction.all {
            guard case let .verified(transaction) = result, transaction.id == identifier,
                  transaction.productID == product, transaction.environment == .production,
                  transaction.ownershipType == .purchased, transaction.revocationDate == nil,
                  let kind = VerifiedPaywallPurchase(price: transaction.price,
                                                     freeTrial: transaction.offer?.paymentMode == .freeTrial,
                                                     isPurchase: transaction.reason == .purchase),
                  let expiry = transaction.expirationDate else { continue }
            var origin = TrialOrigin(source: source, product: product, started: transaction.purchaseDate,
                                     expiry: expiry, original: transaction.originalID)
            origin.timing = PaywallTiming.purchaseFields
            @Dependency(\.firebaseAnalytics)
            var analytics
            if kind == .paid {
                var fields = origin.fields
                fields.removeValue(forKey: "trial_start_day")
                analytics.logEvent("paywall_paid_purchase", fields)
                return
            }
            guard !origins.contains(where: { $0.original == origin.original && $0.started == origin.started })
            else { return }
            origins.append(origin)
            analytics.logEvent("paywall_trial_started", origin.fields)
            return
        }
    }

    static func reconcile() async {
        guard #available(iOS 17.2, *), !origins.isEmpty else { return }
        let retained = origins.filter { $0.expiry.addingTimeInterval(90 * 86400) > Date() }
        if retained.count != origins.count { origins = retained }
        guard retained.contains(where: { !$0.resolved }) else { return }
        var payments: [TrialOrigin.Payment] = []
        for await result in StoreKit.Transaction.all {
            guard case let .verified(transaction) = result, transaction.environment == .production,
                  transaction.ownershipType == .purchased else { continue }
            payments.append(.init(original: transaction.originalID, product: transaction.productID,
                                  date: transaction.purchaseDate,
                                  paidRenewal: transaction.reason == .renewal &&
                                      transaction.revocationDate == nil && (transaction.price ?? 0) > 0))
        }
        // Reload after suspension so overlapping foreground checks cannot double count.
        var records = origins
        @Dependency(\.firebaseAnalytics)
        var analytics
        for index in records.indices where records[index].resolve(payments) {
            analytics.logEvent("paywall_trial_converted", records[index].fields)
        }
        origins = records
    }
}
