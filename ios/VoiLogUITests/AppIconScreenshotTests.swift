import XCTest

final class AppIconScreenshotTests: XCTestCase {
    private func dismissIconAlert(in app: XCUIApplication) {
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 3) {
            alert.buttons.firstMatch.tap()
        } else {
            let systemAlert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
            if systemAlert.exists { systemAlert.buttons.firstMatch.tap() }
        }
    }

    private func waitForSelection(_ button: XCUIElement) {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 10), .completed)
    }

    func test_selectNewPresetAndRestoreAfterRelaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--app-icon-ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        addUIInterruptionMonitor(withDescription: "Icon changed") { alert in
            alert.buttons.firstMatch.tap()
            return true
        }
        app.launch()
        let teal = app.buttons["AppIcon_Teal"]
        XCTAssertTrue(teal.waitForExistence(timeout: 15))
        if !teal.isHittable { app.swipeUp() }
        teal.tap()
        dismissIconAlert(in: app)
        waitForSelection(teal)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "app-icon-selected-teal"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
        app.launch()
        XCTAssertTrue(teal.waitForExistence(timeout: 15))
        waitForSelection(teal)
        let slate = app.buttons["AppIcon_Slate"]
        app.swipeUp()
        XCTAssertTrue(slate.isHittable)
        slate.tap()
        dismissIconAlert(in: app)
        waitForSelection(slate)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["AppIcon"].waitForExistence(timeout: 15))
        waitForSelection(slate)
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertTrue(springboard.wait(for: .runningForeground, timeout: 5))
        let homeIcon = springboard.icons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "シンプル録音", "Voice Recorder")
        ).firstMatch
        XCTAssertTrue(homeIcon.waitForExistence(timeout: 5))
        XCTAssertTrue(homeIcon.isHittable)
        let home = XCTAttachment(screenshot: springboard.screenshot())
        home.name = "home-icon-slate-after-relaunch"
        home.lifetime = .keepAlways
        add(home)
        app.activate()
        app.swipeDown()
        let original = app.buttons["AppIcon"]
        original.tap()
        dismissIconAlert(in: app)
        waitForSelection(original)
    }
}
