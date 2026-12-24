import XCTest
@testable import VoiLog

final class PaywallExperimentTests: XCTestCase {
    func testOnlyDedicatedCurrentOfferingsEnroll() {
        for locale in ["ja-JP", "en", "en-GB", "zh-Hans-CN", "zh-Hant-TW"] {
            let language = PaywallExperiment.normalized(locale)
            for (key, variant) in [("ios_compare_v1_a", "A"), ("ios_compare_v1_b", "B")] {
                let group = PaywallExperiment.resolve(current: key, language: language, validPair: true)
                XCTAssertEqual(group.variant.rawValue, variant)
                XCTAssertEqual(group.mode, .live)
                let fields = group.parameters(["has_trial": true], source: "settings")
                XCTAssertEqual(fields["offering_id"] as? String, key)
                XCTAssertEqual(fields["variant"] as? String, variant)
                XCTAssertEqual(fields["experiment_id"] as? String, "expe1c6dd3d7e")
                XCTAssertEqual(fields["source"] as? String, "settings")
                XCTAssertEqual(fields["entry_source"] as? String, "settings")
                XCTAssertEqual(fields["paywall_language"] as? String, language)
                XCTAssertEqual(fields["has_trial"] as? Bool, true)
            }
        }
    }

    func testExcludedMissingOrInvalidOfferingNeverShowsTreatment() {
        for locale in ["fr", "zh", "zh-CN", "english", nil] {
            let language = PaywallExperiment.normalized(locale)
            let group = PaywallExperiment.resolve(current: PaywallExperiment.treatment, language: language, validPair: true)
            XCTAssertEqual(group.mode, .excluded)
            XCTAssertEqual(group.variant, .a)
            XCTAssertEqual(group.offering, "default")
        }
        for current in ["default", "unknown", nil, "ios_compare_v1_b", "ios_compare_v1_a"] {
            let group = PaywallExperiment.resolve(current: current, language: "ja", validPair: false)
            XCTAssertEqual(group.variant, .a)
            XCTAssertEqual(group.mode, current == "default" ? .off : .fallback)
            XCTAssertEqual(group.offering, "default")
        }
    }

    func testPurchaseUsesDisplayedSnapshotEvenAfterReassignment() async throws {
        final class Spy: MockPurchaseManager {
            var purchased: String?
            override func purchaseAnnual() async throws { purchased = "annual" }
            override func purchasePro() async throws { purchased = "pro" }
        }
        let manager = Spy()
        manager.currentOffering = PaywallExperiment.treatment
        let snapshot = try await manager.paywallCatalog(language: "ja")
        manager.currentOffering = PaywallExperiment.control
        let annual = try XCTUnwrap(snapshot.selected(annual: true))
        XCTAssertEqual(snapshot.experiment.offering, PaywallExperiment.treatment)
        XCTAssertEqual(annual.packageID, "$rc_annual")
        XCTAssertEqual(annual.productID, "annual")
        XCTAssertEqual(annual.plan.price, "¥9,000")
        XCTAssertEqual(annual.trial, .days(7))
        try await annual.purchase()
        XCTAssertEqual(manager.purchased, "annual")
        try await snapshot.selected(annual: false)?.purchase()
        XCTAssertEqual(manager.purchased, "pro")
        XCTAssertEqual(snapshot.selected(annual: false)?.packageID, "$rc_monthly")
        XCTAssertEqual(snapshot.selected(annual: false)?.productID, "pro")
    }

    func testSavingsOnlyWhenComparable() {
        func plan(_ amount: Decimal?, _ currency: String?) -> PaywallPlan {
            PaywallPlan(name: "", price: "¥1,000", amount: amount, currency: currency)
        }
        XCTAssertEqual(plan(9000, "JPY").savings(over: plan(1000, "JPY")), 25)
        XCTAssertEqual(plan(89.99, "USD").savings(over: plan(9.99, "USD")), 24)
        XCTAssertEqual(plan(328, "CNY").savings(over: plan(38, "CNY")), 28)
        XCTAssertEqual(plan(2690, "TWD").savings(over: plan(290, "TWD")), 22)
        XCTAssertNil(plan(9000, "JPY").savings(over: plan(1000, "CNY")))
        XCTAssertNil(plan(1, nil).savings(over: plan(1, nil)))
        XCTAssertNil(plan(nil, "USD").savings(over: plan(1, "USD")))
        XCTAssertNil(plan(12, "USD").savings(over: plan(1, "USD")))
        XCTAssertNil(plan(1, "USD").savings(over: plan(0, "USD")))
    }
}
