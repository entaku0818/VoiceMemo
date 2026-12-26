import RevenueCat
import XCTest
@testable import VoiLog

final class TrialAttributionTests: XCTestCase {
    func testEntryPreservesAssignmentAndRejectsArbitraryText() {
        let context = PresentedOfferingContext(offeringIdentifier: "ios_compare_v1_b", placementIdentifier: nil,
                                               targetingContext: .init(revision: 2, ruleId: "test"))
        let tagged = context.recordingEntry("settings")
        XCTAssertEqual(tagged.placementIdentifier, "settings")
        XCTAssertEqual(tagged.offeringIdentifier, context.offeringIdentifier)
        XCTAssertEqual(tagged.targetingContext?.ruleId, "test")
        XCTAssertNil(context.recordingEntry("unknown").placementIdentifier)
        XCTAssertEqual(tagged.recordingEntry("monthly_launch").placementIdentifier, "settings")
    }

    func testOnlyMatchingFirstPaidRenewalOnce() throws {
        let now = Date()
        var trial = TrialOrigin(source: "feature_gate", product: "annual", started: now.addingTimeInterval(-604800),
                                expiry: now, original: 5)
        let payment = TrialOrigin.Payment(original: 5, product: "annual", date: now, paidRenewal: true)
        XCTAssertFalse(trial.resolve([.init(original: 6, product: "annual", date: now, paidRenewal: true),
                                      .init(original: 5, product: "pro", date: now, paidRenewal: true),
                                      .init(original: 5, product: "annual", date: trial.started, paidRenewal: false)]))
        XCTAssertTrue(trial.resolve([payment]))
        let data = try JSONEncoder().encode(trial)
        trial = try JSONDecoder().decode(TrialOrigin.self, from: data)
        XCTAssertFalse(trial.resolve([payment]))
        XCTAssertEqual(trial.fields["entry_source"] as? String, "feature_gate")
        XCTAssertNil(trial.fields["original"])
    }

    func testIgnoreLaterRenewalWhenFirstPeriodWasNotPaid() {
        let now = Date()
        var trial = TrialOrigin(source: "settings", product: "pro", started: now.addingTimeInterval(-604800),
                                expiry: now, original: 5)
        XCTAssertFalse(trial.resolve([.init(original: 5, product: "pro", date: now + 86400, paidRenewal: true),
                                      .init(original: 5, product: "pro", date: now, paidRenewal: false)]))
        XCTAssertTrue(trial.resolved)
    }
}
