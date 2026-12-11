import XCTest

/// Kiểm tra hành vi của app.
final class TodoAppUITests: UITestCase {
    @MainActor
    func testEmptyStateOnFirstLaunch() throws {
        let app = launchApp()
        XCTAssertTrue(app.staticTexts["Chưa có việc nào"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAddThenCompleteTodo() throws {
        let app = launchApp()

        let row = addTodo("Hoc SwiftUI", in: app)
        XCTAssertTrue(waitForValue(row, "Chưa xong"))

        row.tap()
        XCTAssertTrue(waitForValue(row, "Đã xong"))
    }

    @MainActor
    func testSaveDisabledForBlankTitle() throws {
        let app = launchApp()

        app.buttons["addButton"].tap()
        type("   ", into: app.textFields["titleField"], in: app)

        XCTAssertFalse(app.buttons["saveButton"].isEnabled)
    }
}
