import XCTest

/// Đi qua các màn hình chính và chụp lại để xem giao diện trên CI.
/// Mỗi bài học thêm màn hình mới thì thêm vài bước `snapshot(...)` vào đây.
final class ScreenshotTests: UITestCase {
    @MainActor
    func testCaptureMainScreens() throws {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["Chưa có việc nào"].waitForExistence(timeout: 10))
        snapshot("01-danh-sach-rong")

        app.buttons["addButton"].tap()
        let field = app.textFields["titleField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Hoc Swift co ban")
        snapshot("02-sheet-them-viec")
        app.buttons["saveButton"].tap()

        addTodo("Hoc SwiftUI", in: app)
        addTodo("Viet unit test", in: app)
        app.buttons["todo-Hoc Swift co ban"].tap()
        snapshot("03-danh-sach-co-du-lieu")

        app.segmentedControls.buttons["Đã xong"].tap()
        snapshot("04-loc-da-xong")
    }
}
