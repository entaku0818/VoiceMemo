import XCTest
@testable import VoiLog

final class PaywallExperimentTests: XCTestCase {
    func testStableAssignmentAndStop() {
        for draw in [true, false] {
            let name = UUID().uuidString
            let defaults = UserDefaults(suiteName: name)!
            defer { defaults.removePersistentDomain(forName: name) }
            let first = PaywallExperiment.resolve(enabled: true, language: "ja-JP", defaults: defaults) { draw }
            XCTAssertEqual(first.variant, draw ? .b : .a)
            XCTAssertEqual(first.mode, .live)
            let next = PaywallExperiment.resolve(enabled: true, language: "ja", defaults: UserDefaults(suiteName: name)!) { !draw }
            XCTAssertEqual(first, next)
            let stopped = PaywallExperiment.resolve(enabled: false, language: "ja", defaults: defaults)
            XCTAssertEqual(stopped, PaywallExperiment(variant: .a, mode: .off))
        }
    }

    func testExclusionAndParameters() {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for language in ["fr", "zh", "zh-CN", "english", nil] {
            let excluded = PaywallExperiment.resolve(enabled: true, language: language, defaults: defaults)
            XCTAssertEqual(excluded, PaywallExperiment(variant: .a, mode: .excluded))
        }
        XCTAssertNil(defaults.string(forKey: PaywallExperiment.key))
        let group = PaywallExperiment(variant: .b, mode: .live)
        let fields = group.parameters(["has_trial": true], source: "settings")
        XCTAssertEqual(fields["source"] as? String, "settings")
        XCTAssertEqual(fields["variant"] as? String, "B")
        XCTAssertEqual(fields["experiment_mode"] as? String, "live")
        XCTAssertEqual(fields["experiment_id"] as? String, PaywallExperiment.key)
        XCTAssertEqual(fields["has_trial"] as? Bool, true)
    }

    func testAllSupportedLanguagesKeepOneAssignment() {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        for language in ["ja", "en", "en-GB", "zh-Hans", "zh-Hans-CN", "zh-Hant", "zh-Hant-TW"] {
            let group = PaywallExperiment.resolve(enabled: true, language: language, defaults: defaults) { language == "ja" }
            XCTAssertEqual(group, PaywallExperiment(variant: .b, mode: .live))
            let stopped = PaywallExperiment.resolve(enabled: false, language: language, defaults: defaults)
            XCTAssertEqual(stopped, PaywallExperiment(variant: .a, mode: .off))
        }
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
