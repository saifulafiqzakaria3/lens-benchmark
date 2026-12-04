import XCTest

/// Development check: every identifier from spec/app-release1.md exists.
/// Needs the mock server on localhost:8080.
final class IdentifierTests: XCTestCase {
    @MainActor
    func testIdentifiers() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-bench", "1"]
        app.launch()

        XCTAssertTrue(app.descendants(matching: .any)["bench_status"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["tab_feed"].waitForExistence(timeout: 5), "tab_feed")
        XCTAssertTrue(app.buttons["tab_lab"].waitForExistence(timeout: 5), "tab_lab")
        XCTAssertTrue(app.descendants(matching: .any)["feed_list"].exists, "feed_list")
        let card = app.descendants(matching: .any)["feed_card_0"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "feed_card_0")
        XCTAssertTrue(app.buttons["feed_like_0"].exists, "feed_like_0")
        XCTAssertTrue(app.buttons["feed_like_0"].label.hasPrefix("Like photo by "), "like label")

        app.buttons["feed_like_0"].tap()
        card.buttons.firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["detail_screen"].waitForExistence(timeout: 5), "detail_screen")
        XCTAssertTrue(app.descendants(matching: .any)["detail_image"].exists, "detail_image")
        XCTAssertTrue(app.descendants(matching: .any)["detail_palette"].exists, "detail_palette")
        XCTAssertTrue(app.buttons["detail_close"].exists, "detail_close")
        let image = app.descendants(matching: .any)["detail_image"]
        let before = image.frame.width
        image.doubleTap()
        sleep(1)
        print("DOUBLETAP width \(before) -> \(image.frame.width)")
        XCTAssertGreaterThan(image.frame.width, before * 1.5, "double-tap zooms to 2x")
        image.doubleTap()
        sleep(1)
        XCTAssertEqual(image.frame.width, before, accuracy: 1, "double-tap back to 1x")
        app.buttons["detail_close"].tap()
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        // Swipe-down dismiss past 120 pt.
        card.buttons.firstMatch.tap()
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        sleep(1)
        let start = image.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 200)), withVelocity: 300, thenHoldForDuration: 0)
        XCTAssertTrue(app.descendants(matching: .any)["detail_screen"].waitForNonExistence(timeout: 5), "swipe-down dismiss")

        // Pull to refresh keeps the like on card 0.
        XCTAssertTrue(app.buttons["feed_like_0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["feed_like_0"].isSelected, "liked before refresh")
        let top = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 350)), withVelocity: 600, thenHoldForDuration: 0.5)
        sleep(2)
        XCTAssertTrue(app.buttons["feed_like_0"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["feed_like_0"].isSelected, "liked after refresh")

        app.buttons["tab_lab"].tap()
        for id in ["lab_filter_run", "lab_sort_ui_run", "lab_sort_bg_run", "lab_chart_start"] {
            XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 5), id)
        }
        for id in ["lab_filter_result", "lab_sort_result", "lab_chart_result"] {
            XCTAssertTrue(app.staticTexts[id].exists, id)
        }
        app.buttons["lab_sort_bg_run"].tap()
        let sort = app.staticTexts["lab_sort_result"]
        let done = NSPredicate(format: "label CONTAINS '1310 / 2146139053 / 4294962121'")
        expectation(for: done, evaluatedWith: sort)
        waitForExpectations(timeout: 10)
        print("TREE\n\(app.debugDescription)")
    }
}
