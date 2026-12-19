import XCTest

/// Synthetic data + real production views/reducers. No recording store or external services are used.
final class RecordingGrowthUITests: XCTestCase {
    private let meetingID = "22222222-2222-2222-2222-222222222222"

    private func dismissSystemPrompts() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 2) {
            let deny = alert.buttons["許可しない"]
            if deny.exists { deny.tap() }
        }
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--growth-review-ui-test", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        if ProcessInfo.processInfo.environment["GROWTH_ANALYTICS_SDK_PROBE"] == "1" {
            app.launchArguments += ["--growth-analytics-sdk-probe", "-FIRDebugEnabled", "-FIRAnalyticsDebugEnabled"]
        }
        app.launch()
        dismissSystemPrompts()
        XCTAssertTrue(app.staticTexts["会議サンプル"].waitForExistence(timeout: 15))
        return app
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openMeetingDetails(_ app: XCUIApplication) {
        app.buttons["memo-menu-" + meetingID].tap()
        app.buttons["詳細情報"].tap()
    }

    func testSceneEditingAndPracticePlayback() {
        let app = launch()
        capture(app, "growth-list-before-edit")
        openMeetingDetails(app)
        app.buttons["scene-" + meetingID].tap()
        app.buttons["会議"].tap()
        XCTAssertTrue(app.buttons["scene-" + meetingID].label.contains("会議"))
        app.buttons["閉じる"].tap()
        XCTAssertFalse(app.buttons["scene-filter"].exists)
        app.buttons["search-filter-toggle"].tap()
        app.buttons["scene-filter"].tap()
        app.buttons["練習録音"].tap()
        XCTAssertTrue(app.staticTexts["プレゼン練習サンプル"].exists)
        XCTAssertFalse(app.staticTexts["会議サンプル"].exists)
        app.buttons["聴き返して練習"].tap()
        XCTAssertTrue(app.buttons["1x (標準)"].waitForExistence(timeout: 5))
        app.buttons["1x (標準)"].tap()
        XCTAssertTrue(app.buttons["1.25x"].waitForExistence(timeout: 5))
        app.buttons["A"].tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "A:")).firstMatch.exists)
        capture(app, "growth-practice-playback")
    }

    func testSavedMinutesSearchAndReminderEditing() {
        let app = launch()
        let search = app.textFields.firstMatch
        search.tap()
        search.typeText("十二万円")
        XCTAssertTrue(app.staticTexts["会議サンプル"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["プレゼン練習サンプル"].exists)
        XCTAssertTrue(app.staticTexts["議事録"].exists)
        capture(app, "growth-saved-minutes-search")
        app.buttons["search-hit-" + meetingID + "-minutes"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "十二万円")).firstMatch.waitForExistence(timeout: 5))
        capture(app, "growth-search-result-content")
        app.buttons["閉じる"].tap()
        openMeetingDetails(app)
        app.buttons["振り返り通知"].tap()
        XCTAssertTrue(app.buttons["reviewReminderSave"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["通知に録音名や会話の内容は表示しません。"].exists)
        capture(app, "growth-reminder-editor")
        app.buttons["reviewReminderSave"].tap()
        XCTAssertTrue(app.buttons["振り返り通知"].waitForExistence(timeout: 5))
        app.buttons["振り返り通知"].tap()
        XCTAssertTrue(app.buttons["reviewReminderCancel"].waitForExistence(timeout: 5))
        capture(app, "growth-reminder-scheduled")
        app.buttons["reviewReminderCancel"].tap()
    }

    func testLargeTypeAndLandscapeLayout() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--growth-review-ui-test", "--growth-large-type", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        dismissSystemPrompts()
        XCTAssertTrue(app.buttons["search-filter-toggle"].waitForExistence(timeout: 15))
        app.buttons["search-filter-toggle"].tap()
        XCTAssertTrue(app.buttons["scene-filter"].exists)
        capture(app, "growth-large-type-list")
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.windows.firstMatch.frame.width > app.windows.firstMatch.frame.height
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 10), .completed)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["scene-filter"].exists)
        capture(app, "growth-large-type-landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    func testReminderPermissionDenialKeepsEditorOpen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--growth-review-ui-test", "--growth-denied-reminder", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        app.launch()
        dismissSystemPrompts()
        XCTAssertTrue(app.staticTexts["会議サンプル"].waitForExistence(timeout: 15))
        openMeetingDetails(app)
        app.buttons.matching(identifier: "振り返り通知").firstMatch.tap()
        app.buttons["reviewReminderSave"].tap()
        XCTAssertTrue(app.staticTexts["通知が許可されていません。設定アプリで通知を許可してください。"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["reviewReminderSave"].exists)
        capture(app, "growth-reminder-denied")
    }

    func testSavedSpeakerFilteringAndSharing() {
        let app = launch()
        app.buttons["transcript-" + meetingID].tap()
        XCTAssertTrue(app.segmentedControls.buttons["AI"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["AI"].tap()
        XCTAssertTrue(app.buttons["speakerReview.filter"].waitForExistence(timeout: 5))
        app.buttons["speakerReview.filter"].tap()
        app.buttons["B"].tap()
        XCTAssertTrue(app.staticTexts["資料は金曜日までに共有します。"].exists)
        XCTAssertFalse(app.staticTexts["来月の展示会を確認します。"].exists)
        capture(app, "growth-speaker-B-review")
        app.buttons["speakerReview.share"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 5) || app.buttons["コピー"].exists)
        capture(app, "growth-speaker-share-sheet")
        if ProcessInfo.processInfo.environment["GROWTH_ANALYTICS_SDK_PROBE"] == "1" {
            app.cells["コピー"].tap()
        }
    }
}
