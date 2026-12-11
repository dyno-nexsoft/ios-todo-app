import XCTest

/// Đi qua các màn hình chính và chụp lại để xem giao diện trên CI.
/// Mỗi bài học thêm màn hình mới thì thêm vài bước `snapshot(...)` vào đây.
/// Tên ảnh bắt đầu bằng số để xếp đúng thứ tự trong comment PR.
final class ScreenshotTests: UITestCase {
    /// Bài 1–5: luồng thêm việc từ danh sách rỗng.
    @MainActor
    func testCaptureMainScreens() throws {
        let app = launchApp()

        XCTAssertTrue(app.staticTexts["Chưa có việc nào"].waitForExistence(timeout: 10))
        snapshot("01-danh-sach-rong")

        app.buttons["addButton"].tap()
        type("Hoc Swift co ban", into: app.textFields["titleField"], in: app)
        snapshot("02-sheet-them-viec")
        app.buttons["saveButton"].tap()

        addTodo("Hoc SwiftUI", in: app)
        addTodo("Viet unit test", in: app)
        app.buttons["todo-Hoc Swift co ban"].tap()
        snapshot("03-danh-sach-co-du-lieu")

        app.segmentedControls.buttons["Đã xong"].tap()
        snapshot("04-loc-da-xong")
    }

    /// Bài 6: các tab với dữ liệu mẫu.
    @MainActor
    func testCaptureTabs() throws {
        let app = launchApp(["-seed-sample-data"])
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))

        openTab("Thống kê", in: app)
        XCTAssertTrue(app.staticTexts["Tiến độ hoàn thành"].waitForExistence(timeout: 5))
        snapshot("05-thong-ke")

        openTab("Cài đặt", in: app)
        XCTAssertTrue(app.staticTexts["Phiên bản"].waitForExistence(timeout: 5))
        snapshot("06-cai-dat")
    }

    /// Bài 6: Dark Mode, ép qua tham số "-appearance dark" (giống chọn "Tối" trong Cài đặt).
    @MainActor
    func testCaptureDarkMode() throws {
        let app = launchApp(["-seed-sample-data", "-appearance", "dark"])
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))
        snapshot("07-danh-sach-toi")

        openTab("Thống kê", in: app)
        XCTAssertTrue(app.staticTexts["Tiến độ hoàn thành"].waitForExistence(timeout: 5))
        snapshot("08-thong-ke-toi")
    }

    /// Bài 6: Dynamic Type, người dùng tăng cỡ chữ trong Cài đặt của iPhone.
    @MainActor
    func testCaptureLargeText() throws {
        let app = launchApp([
            "-seed-sample-data",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ])
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))
        snapshot("09-chu-lon")

        // Tab Cài đặt với chữ lớn: kiểm chứng bằng mắt phần Dynamic Type mà audit không đo được
        openTab("Cài đặt", in: app)
        XCTAssertTrue(app.staticTexts["Giao diện"].waitForExistence(timeout: 5))
        snapshot("13-cai-dat-chu-lon")
    }

    /// Bài 7: cùng app, chạy bằng tiếng Anh. Dữ liệu người dùng (tên việc) giữ nguyên,
    /// chỉ phần giao diện được dịch.
    @MainActor
    func testCaptureEnglish() throws {
        let app = launchApp(["-seed-sample-data"], language: "en")
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["To-dos"].exists || app.navigationBars["To-dos"].exists)
        snapshot("10-en-danh-sach")

        openTab("Statistics", in: app)
        XCTAssertTrue(app.staticTexts["Completion progress"].waitForExistence(timeout: 5))
        snapshot("11-en-thong-ke")

        openTab("Settings", in: app)
        XCTAssertTrue(app.staticTexts["Version"].waitForExistence(timeout: 5))
        snapshot("12-en-cai-dat")
    }
}
