import CIShared
import XCTest

/// Đi qua các màn hình chính và chụp lại để xem giao diện trên CI.
/// Tên ảnh bắt đầu bằng số để xếp đúng thứ tự trong comment PR và docs/screenshots.
final class ScreenshotTests: UITestCase {
    /// Màn Kết nối (lần đầu mở app).
    @MainActor
    func testCaptureConnectScreen() throws {
        let app = launchApp()
        XCTAssertTrue(element(AccessibilityID.addressField, in: app).waitForExistence(timeout: 10))
        snapshot("01-ket-noi")
    }

    /// Luồng chính: danh sách → chi tiết job lỗi → log → Build → Máy chủ → Cài đặt.
    @MainActor
    func testCaptureMainScreens() throws {
        let app = launchDemo()
        snapshot("02-danh-sach-job")

        openJob("j-demo-107", in: app)
        snapshot("03-chi-tiet-job-loi")

        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
        snapshot("04-log")

        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        snapshot("05-build")

        openTab("Máy chủ", in: app)
        // Chờ tiêu đề mục ở ĐẦU màn hình. Mục "Dịch vụ" nằm cuối, sát thanh tab: List chưa chắc
        // đã tạo nó trong cây trợ năng, nên chờ nó thì test lúc được lúc không (flaky).
        XCTAssertTrue(element(containing: "Đang chạy (", in: app).waitForExistence(timeout: 10))
        snapshot("06-may-chu")

        openTab("Cài đặt", in: app)
        XCTAssertTrue(element(AccessibilityID.disconnectButton, in: app).waitForExistence(timeout: 5))
        snapshot("07-cai-dat")
    }

    /// Dark Mode: danh sách và log của job đang chạy.
    @MainActor
    func testCaptureDarkMode() throws {
        let app = launchDemo([LaunchArgument.appearance, "dark"])
        snapshot("08-danh-sach-toi")

        openJob("j-demo-108", in: app)
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "xcodebuild archive", in: app).waitForExistence(timeout: 10))
        snapshot("09-log-dang-chay-toi")
    }

    /// Tiếng Anh: cùng dữ liệu, chỉ giao diện được dịch.
    @MainActor
    func testCaptureEnglish() throws {
        let app = launchDemo(language: "en")
        XCTAssertTrue(app.navigationBars["Jobs"].exists || app.staticTexts["Jobs"].exists)
        snapshot("10-en-danh-sach")

        openJob("j-demo-107", in: app)
        XCTAssertEqual(element(AccessibilityID.jobState, in: app).label, "Failed")
        snapshot("11-en-chi-tiet")

        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        snapshot("12-en-build")
    }

    /// Chữ cỡ lớn (Dynamic Type): kiểm chứng bằng mắt phần audit không đo được.
    @MainActor
    func testCaptureLargeText() throws {
        let app = launchDemo(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        snapshot("13-danh-sach-chu-lon")

        openJob("j-demo-107", in: app)
        snapshot("14-chi-tiet-chu-lon")

        // Ô nhập của form build với chữ lớn (audit không đo được ô nhập SwiftUI, xem AccessibilityAuditTests)
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        snapshot("15-build-chu-lon")
    }
}
