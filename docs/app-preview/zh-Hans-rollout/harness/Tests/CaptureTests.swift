import XCTest
final class CaptureTests: XCTestCase {
    func testCapture() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.entaku.VoiLogDevelop")
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
            "-first_launch", "YES", "-tutorial_completed", "YES", "-first_recording_completed", "YES",
            "-HasPurchasedProduct", "YES", "-recording_completed_count", "0", "-FIRDebugEnabled"]
        app.launch()
        sleep(6)
        app.tabBars.buttons["播放"].tap()
        // Only disposable recordings from this task's dedicated simulator.
        for title in ["声のメモ", "课程笔记：重点复习"] {
            let cell = app.cells.containing(.staticText, identifier: title).firstMatch
            if cell.exists {
                cell.buttons["更多"].firstMatch.tap()
                XCTAssertTrue(app.buttons["删除"].firstMatch.waitForExistence(timeout: 5))
                app.buttons["删除"].firstMatch.tap()
                if app.alerts.buttons["删除"].exists { app.alerts.buttons["删除"].tap() }
            }
        }
        app.tabBars.buttons["录音"].tap()
        XCTAssertTrue(app.staticTexts["准备录音"].waitForExistence(timeout: 8))
        print("ZH_READY " + Date().description)
        capture(app,"01-ready")
        sleep(5)
        print("ZH_RECORD " + Date().description)
        app.buttons.matching(NSPredicate(format:"label == ''")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["录音中..."].waitForExistence(timeout: 8))
        sleep(12)
        capture(app,"02-recording")
        print("ZH_STOP " + Date().description)
        app.buttons.matching(NSPredicate(format:"label == ''")).firstMatch.tap()
        let title=app.alerts.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        title.tap(); title.typeText("课程笔记：重点复习")
        capture(app,"03-title")
        print("ZH_TITLE " + Date().description)
        sleep(2)
        print("ZH_SAVE " + Date().description)
        app.alerts.buttons["保存"].tap()
        XCTAssertTrue(app.staticTexts["课程笔记：重点复习"].waitForExistence(timeout: 8))
        sleep(2)
        capture(app,"04-list")
        print("ZH_PLAY " + Date().description)
        app.staticTexts["课程笔记：重点复习"].firstMatch.tap()
        XCTAssertTrue(app.buttons["pause.circle.fill"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        print("ZH_A " + Date().description)
        app.buttons["A"].tap()
        sleep(2)
        print("ZH_B " + Date().description)
        app.buttons["B"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"label BEGINSWITH 'A:'")).firstMatch.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"label BEGINSWITH 'B:'")).firstMatch.exists)
        capture(app,"05-ab-loop")
        print("ZH_AB_TREE\n" + app.debugDescription)
        sleep(3)
        for _ in 0..<5 {
            let speed=app.buttons.matching(NSPredicate(format:"label IN %@",["1x（正常）","1.25x","1.5x","1.75x","2x","0.5x","0.75x"])).firstMatch
            print("ZH_SPEED " + speed.label + " " + Date().description)
            speed.tap()
        }
        XCTAssertTrue(app.buttons["0.5x"].exists)
        capture(app,"06-half-speed")
        print("ZH_SLOW " + Date().description)
        var samples:[String]=[]
        for _ in 0..<8 {
            samples.append(String(describing:app.sliders.firstMatch.value ?? "nil"))
            sleep(1)
        }
        print("ZH_LOOP_PROGRESS " + samples.joined(separator:","))
        capture(app,"07-loop-replay")
        print("ZH_FINAL_TREE\n" + app.debugDescription)
        print("ZH_DONE " + Date().description)
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let shot=XCTAttachment(screenshot:app.screenshot());shot.name=name;shot.lifetime = .keepAlways;add(shot)
    }
}
