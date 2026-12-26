import XCTest
@testable import VoiLog

final class PaywallTimingTests: XCTestCase {
    private let now = Date()
    private let suite = UUID().uuidString
    private lazy var store = UserDefaults(suiteName: suite)!

    override func tearDown() {
        store.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testExistingInstallDoesNotBecomeNew() {
        store.set(1, forKey: "appUsageCount")
        store.set(3, forKey: "AdBasedTranscriptionUnlockCount")
        PaywallTiming.launch(store)
        XCTAssertEqual(Set(PaywallTiming.snapshot(store).values), ["unknown"])
        PaywallTiming.saved(60, defaults: store)
        PaywallTiming.transcribed(store)
        let fields = PaywallTiming.snapshot(store)
        XCTAssertEqual(fields["pw_last_duration"], "m1_5")
        XCTAssertEqual(fields["pw_recordings"], "unknown")
        XCTAssertEqual(fields["pw_transcribed"], "yes")
    }

    func testSnapshotAndBoundaries() {
        PaywallTiming.launch(store, now: now)
        let before = PaywallTiming.snapshot(store, now: now)
        PaywallTiming.launch(store, now: now.addingTimeInterval(600))
        PaywallTiming.saved(10, defaults: store)
        PaywallTiming.saved(1800, defaults: store)
        PaywallTiming.setUnlocks(3, defaults: store, now: now)
        XCTAssertEqual(before, ["pw_recordings": "none", "pw_age": "d0", "pw_transcribed": "no",
                                "pw_quota": "remaining", "pw_last_duration": "none"])
        XCTAssertEqual(PaywallTiming.snapshot(store, now: now)["pw_quota"], "just_exhausted")
        PaywallTiming.setUnlocks(3, defaults: store, now: now.addingTimeInterval(290))
        XCTAssertEqual(PaywallTiming.snapshot(store, now: now.addingTimeInterval(300))["pw_quota"], "exhausted")
        let after = PaywallTiming.snapshot(store, now: now.addingTimeInterval(86400))
        XCTAssertEqual(after["pw_age"], "d1_6")
        XCTAssertEqual(after["pw_last_duration"], "m30_plus")
        XCTAssertEqual(after["pw_recordings"], "r2_4")
        XCTAssertEqual(after["pw_transcribed"], "no")
        XCTAssertEqual(PaywallTiming.snapshot(store, now: now.addingTimeInterval(-1))["pw_age"], "unknown")
    }

    func testVerifiedPriceIsRequiredAndRenewalsAreSeparate() {
        XCTAssertEqual(VerifiedPaywallPurchase(price: 0, freeTrial: true, isPurchase: true), .trial)
        XCTAssertEqual(VerifiedPaywallPurchase(price: 300, freeTrial: false, isPurchase: true), .paid)
        XCTAssertNil(VerifiedPaywallPurchase(price: nil, freeTrial: false, isPurchase: true))
        XCTAssertNil(VerifiedPaywallPurchase(price: 0, freeTrial: false, isPurchase: true))
        XCTAssertNil(VerifiedPaywallPurchase(price: 300, freeTrial: false, isPurchase: false))
        XCTAssertNil(VerifiedPaywallPurchase(price: 300, freeTrial: true, isPurchase: true))
    }

    func testTrialRetainsOriginalBands() throws {
        var origin = TrialOrigin(source: "settings", product: "pro", started: now, expiry: now, original: 1)
        let old = try JSONEncoder().encode(origin)
        XCTAssertNil(try JSONDecoder().decode(TrialOrigin.self, from: old).timing)
        origin.timing = ["pw_age": "d0"]
        let restored = try JSONDecoder().decode(TrialOrigin.self, from: JSONEncoder().encode(origin))
        XCTAssertEqual(restored.fields["pw_age"] as? String, "d0")
    }
}
