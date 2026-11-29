import XCTest

final class AppIconExportUITests: XCTestCase {
    func testSettingsToCustomCodePreviewShareAndRestore() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--app-icon-export-ui-test", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-HasPurchasedProduct", "YES"]
        app.launch()
        openIconSettings(app)
        let code = app.textFields["customIconHex"]
        reveal(code, in: app)
        code.tap()
        dismissKeyboardIntroduction(app)
        code.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "#12G")
        XCTAssertTrue(app.staticTexts["customIconValidation"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["shareCustomIconPNG"].isEnabled)
        code.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "#123abc")
        dismissKeyboardIntroduction(app)
        app.keyboards.buttons["Done"].tap()
        XCTAssertEqual(code.value as? String, "#123ABC")
        let normalized = app.staticTexts["customIconNormalizedHex"]
        XCTAssertTrue(normalized.waitForExistence(timeout: 5))
        XCTAssertEqual(normalized.label, "#123ABC")
        let preview = app.images["customIconPreview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertTrue(preview.label.contains("#123ABC"))
        let share = app.buttons["shareCustomIconPNG"]
        reveal(share, in: app)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: share)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "custom-icon-123ABC-preview"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        share.tap()
        let filename = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "VoiLog-Icon-123ABC-")).firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 10), app.debugDescription)
        let sheet = XCTAttachment(screenshot: app.screenshot())
        sheet.name = "custom-icon-PNG-share-filename"
        sheet.lifetime = .keepAlways
        add(sheet)
        app.terminate()
        app.launch()
        openIconSettings(app)
        reveal(app.textFields["customIconHex"], in: app)
        XCTAssertEqual(app.textFields["customIconHex"].value as? String, "#123ABC")
        XCTAssertTrue(app.images["customIconPreview"].waitForExistence(timeout: 10))
    }

    private func dismissKeyboardIntroduction(_ app: XCUIApplication) {
        let introduction = app.buttons["Continue"]
        if introduction.waitForExistence(timeout: 2) { introduction.tap() }
    }

    private func openIconSettings(_ app: XCUIApplication) {
        let link = app.buttons["settingsAppIcon"]
        reveal(link, in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }
}
