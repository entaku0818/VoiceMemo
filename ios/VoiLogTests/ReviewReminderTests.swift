import XCTest
import UserNotifications
@testable import VoiLog

final class ReviewReminderTests: XCTestCase {
    func testRequestIsPrivateAndDoesNotCollideWithRecordingPrompts() throws {
        let memoID = UUID()
        let date = Date().addingTimeInterval(3600)
        let request = try ReviewReminderClient.request(memoID: memoID, date: date)
        XCTAssertEqual(request.identifier, "voilog_review_" + memoID.uuidString)
        XCTAssertFalse(["voilog_d1", "voilog_d3", "voilog_daily"].contains(request.identifier))
        XCTAssertEqual(ReviewReminderNavigation.memoID(from: request.content.userInfo), memoID)
        XCTAssertEqual(request.content.userInfo.count, 1)
        XCTAssertFalse(request.content.body.contains(memoID.uuidString))
        XCTAssertFalse((request.trigger as? UNCalendarNotificationTrigger)?.repeats ?? true)
        let changed = try ReviewReminderClient.request(memoID: memoID, date: date.addingTimeInterval(3600))
        XCTAssertEqual(changed.identifier, request.identifier)
        let firstFire = try XCTUnwrap((request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate())
        let changedFire = try XCTUnwrap((changed.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate())
        XCTAssertEqual(changedFire.timeIntervalSince(firstFire), 3600, accuracy: 1)
        XCTAssertNotEqual(try ReviewReminderClient.request(memoID: UUID(), date: date).identifier, request.identifier)
    }

    func testPastDateRejected() {
        XCTAssertThrowsError(try ReviewReminderClient.request(memoID: UUID(), date: .distantPast))
    }

    func testDeniedPermissionDoesNotScheduleOrRequestAgain() async {
        do {
            try await ReviewReminderClient.scheduleReminder(memoID: UUID(), date: .distantFuture, status: .denied,
                authorize: { XCTFail("Do not ask again after denial"); return true },
                add: { _ in XCTFail("Denied notification must not be scheduled") })
            XCTFail("Expected denial")
        } catch {
            XCTAssertTrue(error is ReviewReminderClient.Failure)
        }
    }

    func testFirstPermissionRefusalDoesNotSchedule() async {
        do {
            try await ReviewReminderClient.scheduleReminder(memoID: UUID(), date: .distantFuture, status: .notDetermined,
                authorize: { false }, add: { _ in XCTFail("Refused notification must not be scheduled") })
            XCTFail("Expected denial")
        } catch { XCTAssertTrue(error is ReviewReminderClient.Failure) }
    }

    func testAuthorizedSchedulesSelectedRecordingWithoutReasking() async throws {
        let memoID = UUID()
        var received: UUID?
        try await ReviewReminderClient.scheduleReminder(memoID: memoID, date: Date().addingTimeInterval(120), status: .authorized,
            authorize: { XCTFail("Already authorized"); return false },
            add: { received = ReviewReminderNavigation.memoID(from: $0.content.userInfo) })
        XCTAssertEqual(received, memoID)
    }

    func testColdLaunchRouteSurvivesUntilConsumedAndInvalidPayloadIsIgnored() throws {
        let suite = "ReviewReminderTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let memoID = UUID()
        ReviewReminderNavigation.receive(userInfo: [ReviewReminderNavigation.memoIDKey: memoID.uuidString], defaults: defaults)
        ReviewReminderNavigation.receive(userInfo: [ReviewReminderNavigation.memoIDKey: "invalid"], defaults: defaults)
        XCTAssertEqual(ReviewReminderNavigation.takePendingMemoID(defaults: defaults), memoID)
        XCTAssertNil(ReviewReminderNavigation.takePendingMemoID(defaults: defaults))
        XCTAssertNil(ReviewReminderNavigation.memoID(from: [:]))
    }
}
