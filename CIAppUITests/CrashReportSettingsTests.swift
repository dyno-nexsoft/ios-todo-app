import CIShared
import XCTest

/// Firebase (Bài 20) trong UI test: app chạy bình thường với Firebase TẮT.
///
/// Máy CI có file cấu hình Firebase (ghi từ GitHub Secret), nhưng app mở với `LaunchArgument.uiTesting`
/// thì không khởi động Firebase: không gửi sự kiện hay báo cáo lỗi giả lên dự án thật, không chờ mạng.
/// Mục "Báo cáo lỗi" trong Cài đặt ghi "không bật Firebase". Công tắc vẫn bật/tắt được (lưu cho lần dùng thật).
final class CrashReportSettingsTests: UITestCase {
    @MainActor
    func testFirebaseIsOffDuringUITests() {
        // Mở thẳng tab Cài đặt: tab hiện ra = app khởi động được khi Firebase tắt
        let app = launchApp([LaunchArgument.demo, LaunchArgument.tab, AppTab.settings.rawValue])
        XCTAssertTrue(element(AccessibilityID.disconnectButton, in: app).waitForExistence(timeout: 10),
                      "Tab Cài đặt chưa hiện ra")

        // Mục Báo cáo lỗi nằm gần cuối Form: cuộn xuống. Form chỉ tạo các dòng sắp hiện lên màn hình.
        let toggle = app.switches[AccessibilityID.crashReportsToggle]
        let footer = element(AccessibilityID.crashReportsFooter, in: app)
        for _ in 0..<6 where !(toggle.exists && toggle.isHittable && footer.exists) {
            app.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Không thấy công tắc Gửi báo cáo lỗi ẩn danh")
        XCTAssertTrue(footer.waitForExistence(timeout: 5), "Không thấy dòng giải thích dưới công tắc")
        XCTAssertTrue(footer.label.contains("không bật Firebase"),
                      "UI test phải chạy với Firebase tắt. Dòng giải thích: \(footer.label)")

        // Mặc định tắt: phải đồng ý mới gửi (ServerStore.forLaunch xoá khoá cũ mỗi lần UI test mở app)
        XCTAssertEqual(toggle.value as? String, "0")
        snapshot("32-bao-cao-loi")

        // Từ iOS 17, phần tử switch phủ cả dòng: chạm vào mép phải, chỗ có công tắc
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let isOn = NSPredicate(format: "value == '1'")
        expectation(for: isOn, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }
}
