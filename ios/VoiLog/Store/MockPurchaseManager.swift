//
//  MockIAPManager.swift
//  VoiLog
//
//  Created by 遠藤拓弥 on 2024/04/14.
//

import Foundation
import Dependencies
class MockPurchaseManager: PurchaseManagerProtocol {
    @Dependency(\.userDefaults) var userDefaults
    var productName: String
    var productPrice: String
    var shouldThrowError: Bool
    var introTrial: IntroTrial?
    var premiumStatus: Bool?
    var annualDisplayPrice = "¥9,000"
    var previewAmounts: (monthly: Decimal, annual: Decimal, currency: String)?

    init(productName: String = "Premium Plan",
         productPrice: String = "¥1200",
         shouldThrowError: Bool = false,
         introTrial: IntroTrial? = .days(7),
         premiumStatus: Bool? = nil) {
        self.productName = productName
        self.productPrice = productPrice
        self.shouldThrowError = shouldThrowError
        self.introTrial = introTrial
        self.premiumStatus = premiumStatus
    }

    func refreshPremiumStatus() async -> Bool? {
        guard !shouldThrowError, let premiumStatus else { return nil }
        userDefaults.setHasPurchasedProduct(premiumStatus)
        return premiumStatus
    }

    func fetchIntroTrial(isAnnual: Bool) async -> IntroTrial? {
        shouldThrowError ? nil : introTrial
    }

    var currentOffering: String? = PaywallExperiment.baseline

    func paywallCatalog(language: String, source: String = "settings") async throws -> PaywallCatalog {
        let experiment = PaywallExperiment.resolve(current: currentOffering, language: language,
                                                   validPair: true, override: PaywallExperiment.forced)
        let month = PaywallCatalog.Item(plan: try await fetchProPlan(), trial: introTrial,
                                        packageID: "$rc_monthly", productID: "pro", purchase: purchasePro)
        let year = PaywallCatalog.Item(plan: try await fetchAnnualPlan(), trial: introTrial,
                                       packageID: "$rc_annual", productID: "annual", purchase: purchaseAnnual)
        return PaywallCatalog(experiment: experiment, monthly: month, annual: year)
    }

    func fetchProPlan() async throws -> PaywallPlan {
        if shouldThrowError {
            throw PurchaseError.productNotFound
        }
        return PaywallPlan(name: productName, price: productPrice,
                           amount: previewAmounts?.monthly, currency: previewAmounts?.currency)
    }

    func fetchAnnualPlan() async throws -> PaywallPlan {
        if shouldThrowError {
            throw PurchaseError.productNotFound
        }
        return PaywallPlan(name: productName, price: annualDisplayPrice,
                           amount: previewAmounts?.annual, currency: previewAmounts?.currency)
    }

    func purchasePro() async throws {
        if shouldThrowError {
            throw PurchaseError.purchaseFailed
        }
        userDefaults.setHasPurchasedProduct(true)
    }

    func purchaseAnnual() async throws {
        if shouldThrowError {
            throw PurchaseError.purchaseFailed
        }
        userDefaults.setHasPurchasedProduct(true)
    }

    func startOneTimePurchase() async throws {
        if shouldThrowError {
            throw PurchaseError.purchaseFailed
        }
        userDefaults.setHasSupportedDeveloper(true)
    }

    func restorePurchases() async throws {
        if shouldThrowError {
            throw PurchaseError.noEntitlements
        }
        userDefaults.setHasPurchasedProduct(true)
    }
}

// テスト用の便利なファクトリメソッド
extension MockPurchaseManager {
    static var succeeding: MockPurchaseManager {
        MockPurchaseManager(shouldThrowError: false)
    }

    static var failing: MockPurchaseManager {
        MockPurchaseManager(shouldThrowError: true)
    }
}

// カスタムエラーの定義を追加
extension MockPurchaseManager {
    enum PurchaseError: Error {
        case productNotFound
        case purchaseFailed
        case noEntitlements
    }
}

#if DEBUG
extension MockPurchaseManager {
    static func comparisonPreview() -> MockPurchaseManager {
        let mock = MockPurchaseManager(productPrice: "¥1,000")
        if ProcessInfo.processInfo.arguments.contains("--no-trial") { mock.introTrial = nil }
        switch Bundle.main.preferredLocalizations.first {
        case "en":
            mock.productPrice = "$9.99"
            mock.annualDisplayPrice = "$89.99"
            mock.previewAmounts = (9.99, 89.99, "USD")
        case "zh-Hans":
            mock.productPrice = "¥38.00"
            mock.annualDisplayPrice = "¥328.00"
            mock.previewAmounts = (38, 328, "CNY")
        case "zh-Hant":
            mock.productPrice = "NT$290"
            mock.annualDisplayPrice = "NT$2,690"
            mock.previewAmounts = (290, 2690, "TWD")
        default:
            mock.previewAmounts = (1000, 9000, "JPY")
        }
        return mock
    }
}
#endif
