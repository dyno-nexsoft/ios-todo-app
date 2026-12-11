import XCTest

/// Bài 6: TabView, Thống kê, Cài đặt.
final class AppShellUITests: UITestCase {
    @MainActor
    func testTabsShowStatsAndSettings() throws {
        let app = launchApp(["-seed-sample-data"])

        openTab("Thống kê", in: app)
        XCTAssertTrue(app.staticTexts["Tiến độ hoàn thành"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Đã xong 2/5 việc"].exists)

        openTab("Cài đặt", in: app)
        XCTAssertTrue(app.staticTexts["Phiên bản"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testClearDoneTodosFromSettings() throws {
        let app = launchApp(["-seed-sample-data"])
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))

        openTab("Cài đặt", in: app)
        let clearButton = app.buttons["clearDoneButton"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5))
        clearButton.tap()

        let confirm = app.buttons
            .matching(NSPredicate(format: "identifier == 'confirmClearButton' OR label == 'Xoá 2 việc'"))
            .firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        openTab("Việc cần làm", in: app)
        XCTAssertTrue(app.buttons["todo-Viết unit test"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["todo-Học SwiftUI"].exists)
        XCTAssertFalse(app.buttons["todo-Học Swift cơ bản"].exists)
    }
}
