import XCTest

/// Opt-in real-app capture with a premium preference; no mocked views, recorder, or repository.
final class AppPreviewCaptureUITests: XCTestCase {
    func testCapture() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["VOILOG_CAPTURE_PREVIEW"] == "1")
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
                               "-first_launch", "YES", "-tutorial_completed", "YES",
                               "-first_recording_completed", "YES", "-HasPurchasedProduct", "YES", "-recording_completed_count", "0"]
        app.launch()
        addUIInterruptionMonitor(withDescription: "System permissions") { alert in
            let deny = alert.buttons.matching(NSPredicate(format: "label CONTAINS %@", "トラッキングしない")).firstMatch
            if deny.exists { deny.tap(); return true }
            let allow = alert.buttons["許可"]
            if allow.exists { allow.tap(); return true }
            return false
        }
        sleep(8)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let deny = springboard.buttons.matching(NSPredicate(format: "label CONTAINS %@", "トラッキングしない")).firstMatch
            if deny.exists { deny.tap() }
            let allow = springboard.buttons["許可"]
            if allow.exists { allow.tap() }
            sleep(1)
        }
        XCTAssertTrue(app.staticTexts["録音準備完了"].waitForExistence(timeout: 10))
        print("PREVIEW_READY " + Date().description)
        sleep(15) // host starts simctl recording during this lead-in
        capture(app, "01-ready")
        print("PREVIEW_RECORD_TAP " + Date().description)
        app.buttons.matching(NSPredicate(format: "label == ''")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["録音中"].waitForExistence(timeout: 10))
        sleep(7)
        capture(app, "02-recording")
        print("PREVIEW_STOP_TAP " + Date().description)
        app.buttons.matching(NSPredicate(format: "label == ''")).firstMatch.tap()
        let title = app.alerts.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("声のメモ")
        capture(app, "03-save-title")
        sleep(2)
        print("PREVIEW_SAVE_TAP " + Date().description)
        app.alerts.buttons["保存"].tap()
        XCTAssertTrue(app.staticTexts["声のメモ"].waitForExistence(timeout: 10))
        sleep(2)
        capture(app, "04-saved-list")
        print("PLAYBACK_TREE\n" + app.debugDescription)
        print("PREVIEW_PLAY_TAP " + Date().description)
        app.staticTexts["声のメモ"].firstMatch.tap()
        XCTAssertTrue(app.buttons["pause.circle.fill"].firstMatch.waitForExistence(timeout: 5))
        sleep(4)
        capture(app, "05-playing")
        print("PLAYING_TREE\n" + app.debugDescription)
        sleep(3)
        print("PREVIEW_DONE " + Date().description)
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
