import CIShared
import XCTest

/// Bài 16: mục "Thống kê" ở cuối tab Máy chủ có hai biểu đồ (Swift Charts), đọc được bằng VoiceOver.
final class StatsChartTests: UITestCase {
    /// Mở tab Máy chủ, cuộn xuống mục Thống kê: thấy hai biểu đồ, mỗi cột có nhãn cho VoiceOver.
    @MainActor
    func testStatusTabShowsCharts() throws {
        let app = launchDemo()
        openTab("Máy chủ", in: app)
        XCTAssertTrue(element(containing: "Đang chạy (", in: app).waitForExistence(timeout: 10))

        let durationChart = scrollTo(AccessibilityID.durationChart, in: app)

        // Cột của job lỗi #107 (xong gần nhất) có nhãn và giá trị riêng: VoiceOver đọc từng cột.
        let bar = durationChart.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Lần chạy #107"))
            .firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "Cột #107 không có nhãn cho VoiceOver")
        XCTAssertTrue((bar.value as? String)?.contains("Lỗi") == true,
                      "Giá trị của cột #107 phải có kết quả: \(String(describing: bar.value))")

        scrollTo(AccessibilityID.dailyChart, in: app)
        snapshot("26-thong-ke")
    }

    /// Chế độ tối: màu cột và chữ trên trục vẫn đủ tương phản (xem bằng mắt qua ảnh 27).
    @MainActor
    func testCaptureChartsInDarkMode() throws {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.appearance, "dark",
                             LaunchArgument.tab, AppTab.status.rawValue])
        XCTAssertTrue(element(containing: "Đang chạy (", in: app).waitForExistence(timeout: 10))
        scrollTo(AccessibilityID.durationChart, in: app)
        scrollTo(AccessibilityID.dailyChart, in: app)
        snapshot("27-thong-ke-toi")
    }
}

@MainActor
extension UITestCase {
    /// Vuốt lên tới khi phần tử có `identifier` hiện trọn trong vùng nhìn thấy (phía trên thanh tab).
    ///
    /// Dùng cho mục "Thống kê" ở cuối tab Máy chủ (cả AccessibilityAuditTests). Thống kê tải sau
    /// trạng thái máy chủ nên lúc đầu có thể chưa có: vòng lặp vuốt tiếp tới khi thấy (tối đa 6 lần).
    @discardableResult
    func scrollTo(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let target = element(identifier, in: app)
        let tabBar = app.tabBars.firstMatch
        // Không dùng `isHittable`: biểu đồ là vùng chứa (container), không phải nút để chạm vào.
        func isVisible() -> Bool {
            guard target.exists else { return false }
            let bottom = tabBar.exists ? tabBar.frame.minY : app.frame.maxY
            return target.frame.minY >= app.frame.minY && target.frame.maxY <= bottom
        }
        for _ in 0..<6 where !isVisible() {
            app.swipeUp()
        }
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Không thấy phần tử \(identifier)")
        waitUntilStill(target)
        return target
    }

    /// Chờ trang hết trôi sau cú vuốt (vị trí phần tử không đổi giữa hai lần đo). `swipeUp` trả về ngay
    /// khi ngón tay nhấc lên, trang còn trôi thêm một lúc. Audit trợ năng chụp màn hình lúc đó thì đo màu
    /// trên chữ đang chuyển động, báo thiếu tương phản ở vị trí khác nhau mỗi lần (hay gặp trên máy CI chậm).
    private func waitUntilStill(_ element: XCUIElement, timeout: TimeInterval = 5) {
        var last = element.frame
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            RunLoop.current.run(until: .now.addingTimeInterval(0.4))
            let frame = element.frame
            if frame == last { return }
            last = frame
        }
    }
}
