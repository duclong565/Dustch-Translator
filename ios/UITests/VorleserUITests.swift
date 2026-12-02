import XCTest

final class VorleserUITests: XCTestCase {
    private let app = XCUIApplication()
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func test1ReviewFlow() {
        app.launchArguments = ["-tab", "review", "-theme", "milk"]
        app.launch()
        XCTAssert(app.buttons["Lật thẻ"].waitForExistence(timeout: 10))
        app.buttons["Lật thẻ"].tap()
        XCTAssert(app.buttons["Nhớ rồi"].waitForExistence(timeout: 5))
        XCTAssert(app.buttons["Câu"].exists)
        app.buttons["Câu"].tap()
        sleep(1); shot("flipped")
        // Remember every card: the session must end.
        for _ in 0..<40 where !app.staticTexts["Xong rồi!"].exists {
            if app.buttons["Nhớ rồi"].exists { app.buttons["Nhớ rồi"].tap() } else { app.buttons["Lật thẻ"].tap() }
            usleep(400_000)
        }
        XCTAssert(app.staticTexts["Xong rồi!"].exists)
        shot("done")
    }

    func test2LearnFromTopic() {
        app.launchArguments = ["-tab", "packs", "-theme", "night"]
        app.launch()
        app.staticTexts["Nhà ở"].tap()
        let learn = app.buttons["Học"].firstMatch
        XCTAssert(learn.waitForExistence(timeout: 5))
        let before = app.staticTexts.matching(identifier: "Đang học").count
        learn.tap(); sleep(1)
        XCTAssertGreaterThan(app.staticTexts.matching(identifier: "Đang học").count, before)
        shot("topic-night")
    }

    func test3Pixel() {
        app.launchArguments = ["-tab", "review", "-theme", "pixel"]
        app.launch()
        if app.buttons["Lật thẻ"].waitForExistence(timeout: 5) { app.buttons["Lật thẻ"].tap() }
        sleep(1); shot("pixel")
    }

    func test4HomeScreenWidget() {
        app.launchArguments = ["-tab", "review", "-theme", "milk"]
        app.launch(); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5); sleep(1)
        shot("home-edit")
        for name in ["Edit", "Sửa"] where home.buttons[name].exists { home.buttons[name].tap(); break }
        sleep(1)
        for name in ["Add Widget", "Thêm widget"] where home.buttons[name].exists { home.buttons[name].tap(); break }
        sleep(2)
        let search = home.searchFields.firstMatch
        XCTAssert(search.waitForExistence(timeout: 8), home.debugDescription)
        search.tap(); search.typeText("Vorleser"); sleep(3)
        shot("gallery")
        let cell = home.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Vorleser' AND elementType != 49")).allElementsBoundByIndex.last { $0.isHittable }
        cell?.tap(); sleep(3)
        // Pages: word small, word medium, article small, article medium.
        for _ in 0..<3 { home.swipeLeft(); sleep(1) }
        shot("picker")
        let addButton = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget' OR label CONTAINS 'Thêm'")).allElementsBoundByIndex.last { $0.isHittable }
        XCTAssertNotNil(addButton)
        addButton?.tap(); sleep(2)
        XCUIDevice.shared.press(.home); sleep(3)
        shot("placed")
        let die = home.buttons["die"].firstMatch
        XCTAssert(die.waitForExistence(timeout: 10), home.debugDescription)
        die.tap()
        let next = home.buttons["Từ khác"].firstMatch
        XCTAssert(next.waitForExistence(timeout: 10), "the answer must appear after guessing")
        sleep(1); shot("guessed")
        next.tap()
        XCTAssert(home.buttons["die"].firstMatch.waitForExistence(timeout: 10), "a new question must appear")
        sleep(1); shot("next")
    }
}
