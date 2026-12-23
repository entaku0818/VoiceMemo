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
        for language in ["en", "fr", nil] {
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

    @MainActor
    func testSavingsOnlyWhenComparable() {
        XCTAssertEqual(ComparisonPaywall.saving(annual: "¥9,000", monthly: "￥1,000"), 25)
        XCTAssertNil(ComparisonPaywall.saving(annual: "$9", monthly: "¥1,000"))
        XCTAssertNil(ComparisonPaywall.saving(annual: "¥12,000", monthly: "¥1,000"))
        XCTAssertNil(ComparisonPaywall.saving(annual: "", monthly: "¥0"))
    }
}
