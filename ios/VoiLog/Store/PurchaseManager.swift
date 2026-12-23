import StoreKit
import RevenueCat
import os.log
import Dependencies

protocol PurchaseManagerProtocol {
    func fetchProPlan() async throws -> PaywallPlan
    func fetchAnnualPlan() async throws -> PaywallPlan
    func purchasePro() async throws
    func purchaseAnnual() async throws
    func restorePurchases() async throws
    func startOneTimePurchase() async throws
    /// 最新の権利を保存する。取得失敗時は保存済みの権利を変更せず nil を返す。
    func refreshPremiumStatus() async -> Bool?
    /// 表示すべき無料トライアル。無い・対象外・取得失敗なら nil（issue #232）
    func fetchIntroTrial(isAnnual: Bool) async -> IntroTrial?
}

class PurchaseManager: PurchaseManagerProtocol {
    private let logger = OSLog(subsystem: "com.entaku.VoiLog", category: "Purchase")
    static let shared = PurchaseManager()
    @Dependency(\.userDefaults) var userDefaults
    private let fetchPremiumStatus: () async throws -> Bool
    @MainActor private var premiumStatusGeneration: UInt64 = 0

    private enum Package {
        static let pro = "$rc_monthly"
        static let annual = "$rc_annual"
        static let developerSupport = "developerSupport"
    }

    init(fetchPremiumStatus: @escaping () async throws -> Bool = {
        let customerInfo = try await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent)
        return customerInfo.entitlements["premium"]?.isActive == true
    }) {
        self.fetchPremiumStatus = fetchPremiumStatus
    }

    func refreshPremiumStatus() async -> Bool? {
        let generation = await MainActor.run {
            premiumStatusGeneration &+= 1
            return premiumStatusGeneration
        }
        do {
            let isPremium = try await fetchPremiumStatus()
            return await MainActor.run { () -> Bool? in
                guard generation == premiumStatusGeneration else { return nil }
                userDefaults.setHasPurchasedProduct(isPremium)
                return isPremium
            }
        } catch {
            os_log("Premium refresh failed: %{public}@", log: logger, type: .error,
                   Self.analyticsErrorCode(error))
            return nil
        }
    }

    /// Purchases and restores invalidate refreshes that started before the entitlement changed.
    @MainActor
    func recordActivePremiumEntitlement() {
        premiumStatusGeneration &+= 1
        userDefaults.setHasPurchasedProduct(true)
    }

    enum PurchaseError: Error {
        case productNotFound
        case purchaseFailed
        case noEntitlements
        /// ユーザーが購入シートでキャンセルした（失敗として扱わない）
        case cancelled
    }

    /// ユーザーのキャンセルによるエラーか。
    /// RevenueCat はキャンセル時に `ErrorCode.purchaseCancelledError` を投げる。
    /// 以前はこれも `purchaseFailed` に包み直していたため、キャンセルしただけで
    /// 「購入に失敗しました」と表示されていた（issue #230）
    static func isCancellation(_ error: Error) -> Bool {
        if case PurchaseError.cancelled? = error as? PurchaseError { return true }
        if let code = error as? ErrorCode { return code == .purchaseCancelledError }
        let nsError = error as NSError
        return nsError.domain == ErrorCode.errorDomain
            && nsError.code == ErrorCode.purchaseCancelledError.rawValue
    }

    /// Stable, non-localized analytics values; never send SDK error descriptions.
    static func analyticsErrorCode(_ error: Error) -> String {
        if isCancellation(error) { return "cancelled" }
        if let purchaseError = error as? PurchaseError {
            switch purchaseError {
            case .productNotFound: return "product_not_found"
            case .purchaseFailed: return "purchase_failed"
            case .noEntitlements: return "no_entitlements"
            case .cancelled: return "cancelled"
            }
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return "network_error" }
        if nsError.domain == ErrorCode.errorDomain {
            if nsError.code == ErrorCode.networkError.rawValue { return "network_error" }
            return "revenuecat_\(nsError.code)"
        }
        return "unknown"
    }

    func fetchProPlan() async throws -> PaywallPlan {
        os_log("=== Fetch Pro Plan Start ===", log: logger, type: .debug)
        let offerings = try await Purchases.shared.offerings()

        os_log("Current Offering ID: %{public}@", log: logger, type: .debug, offerings.current?.identifier ?? "nil")

        if let current = offerings.current {
            os_log("Packages in offering:", log: logger, type: .debug)
            current.availablePackages.forEach { package in
                os_log("- ID: %{public}@, Product: %{public}@", log: logger, type: .debug,
                       package.identifier, package.storeProduct.productIdentifier)
            }
        }

        guard let offering = offerings.current,
              let package = offering.availablePackages.first(where: { $0.identifier == Package.pro }) else {
            os_log("Pro package not found", log: logger, type: .error)
            throw PurchaseError.productNotFound
        }

        os_log("Found pro package: %{public}@", log: logger, type: .debug, package.identifier)
        os_log("=== Fetch Pro Plan End ===", log: logger, type: .debug)

        let product = package.storeProduct
        let period = product.subscriptionPeriod
        return PaywallPlan(name: product.localizedTitle, price: package.localizedPriceString,
                           amount: period?.unit == .month && period?.value == 1 ? product.price : nil,
                           currency: product.currencyCode)
    }

    func fetchAnnualPlan() async throws -> PaywallPlan {
        let offerings = try await Purchases.shared.offerings()
        guard let offering = offerings.current,
              let package = offering.availablePackages.first(where: { $0.identifier == Package.annual }) else {
            throw PurchaseError.productNotFound
        }
        let product = package.storeProduct
        let period = product.subscriptionPeriod
        return PaywallPlan(name: product.localizedTitle, price: package.localizedPriceString,
                           amount: period?.unit == .year && period?.value == 1 ? product.price : nil,
                           currency: product.currencyCode)
    }

    func fetchIntroTrial(isAnnual: Bool) async -> IntroTrial? {
        guard let offerings = try? await Purchases.shared.offerings(),
              let package = offerings.current?.availablePackages.first(where: {
                  $0.identifier == (isAnnual ? Package.annual : Package.pro)
              }) else {
            return nil
        }
        let product = package.storeProduct
        guard let discount = product.introductoryDiscount else { return nil }
        let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(product: product)
        return IntroTrial.make(
            isFreeTrial: discount.paymentMode == .freeTrial,
            unit: IntroTrial.PeriodUnit(discount.subscriptionPeriod.unit),
            value: discount.subscriptionPeriod.value,
            eligibility: IntroTrial.Eligibility(eligibility)
        )
    }

    func purchasePro() async throws {
        os_log("=== Purchase Pro Start ===", log: logger, type: .debug)
        let offerings = try await Purchases.shared.offerings()

        guard let offering = offerings.current,
              let package = offering.availablePackages.first(where: { $0.identifier == Package.pro }) else {
            os_log("Pro package not found", log: logger, type: .error)
            throw PurchaseError.productNotFound
        }

        do {
            os_log("Starting pro purchase for package: %{public}@", log: logger, type: .debug, package.identifier)
            let (_, customerInfo, userCancelled) = try await Purchases.shared.purchase(package: package)
            if userCancelled { throw PurchaseError.cancelled }

            if customerInfo.entitlements["premium"]?.isActive == true {
                await recordActivePremiumEntitlement()
                os_log("Pro purchase successful", log: logger, type: .debug)
            } else {
                os_log("Pro purchase failed: premium not active", log: logger, type: .error)
                throw PurchaseError.purchaseFailed
            }
        } catch {
            if Self.isCancellation(error) { throw PurchaseError.cancelled }
            os_log("Pro purchase failed: %{public}@", log: logger, type: .error, error.localizedDescription)
            throw error
        }
        os_log("=== Purchase Pro End ===", log: logger, type: .debug)
    }

    func purchaseAnnual() async throws {
        os_log("=== Purchase Annual Start ===", log: logger, type: .debug)
        let offerings = try await Purchases.shared.offerings()
        guard let offering = offerings.current,
              let package = offering.availablePackages.first(where: { $0.identifier == Package.annual }) else {
            throw PurchaseError.productNotFound
        }
        do {
            let (_, customerInfo, userCancelled) = try await Purchases.shared.purchase(package: package)
            if userCancelled { throw PurchaseError.cancelled }
            if customerInfo.entitlements["premium"]?.isActive == true {
                await recordActivePremiumEntitlement()
            } else {
                throw PurchaseError.purchaseFailed
            }
        } catch {
            if Self.isCancellation(error) { throw PurchaseError.cancelled }
            throw error
        }
        os_log("=== Purchase Annual End ===", log: logger, type: .debug)
    }

    func restorePurchases() async throws {
        os_log("=== Restore Purchases Start ===", log: logger, type: .debug)
        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            if customerInfo.entitlements["premium"]?.isActive == true {
                await recordActivePremiumEntitlement()
                os_log("Restore successful", log: logger, type: .debug)
            } else {
                os_log("Restore failed: no entitlements found", log: logger, type: .error)
                throw PurchaseError.noEntitlements
            }
        } catch {
            os_log("Restore failed: %{public}@", log: logger, type: .error, error.localizedDescription)
            throw error
        }
        os_log("=== Restore Purchases End ===", log: logger, type: .debug)
    }

    func startOneTimePurchase() async throws {
        os_log("=== One Time Purchase Start ===", log: logger, type: .debug)
        let offerings = try await Purchases.shared.offerings()

        os_log("Offerings: %{public}@", log: logger, type: .debug, offerings.all.keys.description)
        os_log("Current Offering ID: %{public}@", log: logger, type: .debug, offerings.current?.identifier ?? "nil")

        if let current = offerings.current {
            os_log("Packages in current offering:", log: logger, type: .debug)
            current.availablePackages.forEach { package in
                os_log("- ID: %{public}@", log: logger, type: .debug, package.identifier)
                os_log("  Product: %{public}@", log: logger, type: .debug, package.storeProduct.productIdentifier)
            }
        }

        guard let offering = offerings.current else {
            os_log("No current offering available", log: logger, type: .error)
            throw PurchaseError.productNotFound
        }

        guard let package = offering.availablePackages.first(where: { $0.identifier == Package.developerSupport }) else {
            os_log("Failed to get one time package", log: logger, type: .debug)
            os_log("Available packages: %{public}@", log: logger, type: .debug,
                   offering.availablePackages.map { $0.identifier }.description)
            throw PurchaseError.productNotFound
        }

        os_log("Found package: %{public}@", log: logger, type: .debug, package.identifier)
        os_log("Product ID: %{public}@", log: logger, type: .debug, package.storeProduct.productIdentifier)

        do {
            let (_, customerInfo, _) = try await Purchases.shared.purchase(package: package)
            os_log("Purchase completed", log: logger, type: .debug)
            os_log("Premium status: %{public}@", log: logger, type: .debug,
                   String(customerInfo.entitlements["premium"]?.isActive ?? false))

            if customerInfo.entitlements["premium"]?.isActive == true {
                userDefaults.setHasSupportedDeveloper(true)
            }
        } catch {
            os_log("Purchase failed: %{public}@", log: logger, type: .error, error.localizedDescription)
            throw PurchaseError.purchaseFailed
        }

        os_log("=== One Time Purchase End ===", log: logger, type: .debug)
    }
}

// MARK: - RevenueCat → IntroTrial

private extension IntroTrial.PeriodUnit {
    init?(_ unit: RevenueCat.SubscriptionPeriod.Unit) {
        switch unit {
        case .day: self = .day
        case .week: self = .week
        case .month: self = .month
        case .year: self = .year
        @unknown default: return nil
        }
    }
}

private extension IntroTrial.Eligibility {
    init(_ status: IntroEligibilityStatus) {
        switch status {
        case .eligible: self = .eligible
        case .ineligible: self = .ineligible
        case .noIntroOfferExists: self = .noIntroOfferExists
        case .unknown: self = .unknown
        @unknown default: self = .unknown
        }
    }
}

// MARK: - PurchaseManager Dependency

private enum PurchaseManagerKey: DependencyKey {
    static let liveValue: PurchaseManagerProtocol = PurchaseManager.shared
    static let previewValue: PurchaseManagerProtocol = MockPurchaseManager()
    static let testValue: PurchaseManagerProtocol = MockPurchaseManager()
}

extension DependencyValues {
    /// 課金処理（RevenueCat ラッパー）への依存。
    /// View / Reducer から `PurchaseManager.shared` を直接参照せず、これ経由で注入する。
    var purchaseManager: PurchaseManagerProtocol {
        get { self[PurchaseManagerKey.self] }
        set { self[PurchaseManagerKey.self] = newValue }
    }
}

extension SKProduct {
    var localizedPrice: String? {
        let numberFormatter = NumberFormatter()
        numberFormatter.numberStyle = .currency
        numberFormatter.locale = priceLocale
        return numberFormatter.string(from: price)
    }
}
