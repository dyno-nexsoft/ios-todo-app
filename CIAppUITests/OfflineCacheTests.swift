import CIShared
import XCTest

/// Bộ nhớ offline (Bài 15): danh sách job và log đã xem vẫn xem được khi mất mạng.
///
/// Mặc định UI test dùng bộ nhớ offline chỉ trong RAM: đóng app là mất. Test "đóng app rồi mở lại"
/// mở app với `LaunchArgument.offlineStore`: lần đầu `fresh` (file riêng của UI test, xoá sạch),
/// lần sau `reuse` (giữ dữ liệu lần trước). `LaunchArgument.offline` làm máy chủ giả lập báo mất mạng,
/// nên những gì hiện ra lúc đó chắc chắn đọc từ bộ nhớ offline.
final class OfflineCacheTests: UITestCase {
    /// Mở demo khi có mạng → đóng app → mở lại khi mất mạng: danh sách đã lưu hiện ngay, kèm dòng báo.
    @MainActor
    func testJobListAvailableOfflineAfterRelaunch() throws {
        let online = launchDemo([LaunchArgument.offlineStore, OfflineStoreMode.fresh.rawValue])
        online.terminate()

        let app = launchOffline()
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10),
                      "Danh sách đã lưu không hiện khi mất mạng")
        let banner = element(AccessibilityID.offlineBanner, in: app)
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "Thiếu dòng báo đang xem dữ liệu đã lưu")
        XCTAssertTrue(banner.label.contains("Đang xem dữ liệu lưu lúc"), "Nhãn dòng báo: \(banner.label)")
        snapshot("25-offline")
    }

    /// Log đã xem khi có mạng vẫn mở được sau khi đóng app và mất mạng.
    @MainActor
    func testViewedLogAvailableOfflineAfterRelaunch() throws {
        let online = launchDemo([LaunchArgument.offlineStore, OfflineStoreMode.fresh.rawValue])
        openJob("j-demo-107", in: online)
        element(AccessibilityID.openLogButton, in: online).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: online).waitForExistence(timeout: 10))
        online.terminate()

        let app = launchOffline()
        openJob("j-demo-107", in: app)
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10),
                      "Log đã lưu không hiện khi mất mạng")
        XCTAssertTrue(element(AccessibilityID.offlineBanner, in: app).waitForExistence(timeout: 10))
    }

    /// Cài đặt hiện số job đã lưu, nút "Xoá dữ liệu đã lưu" đưa con số về 0.
    @MainActor
    func testSettingsShowsAndClearsSavedData() throws {
        let app = launchDemo()
        openTab("Cài đặt", in: app)

        // Mục nằm gần cuối Form: cuộn xuống. Form chỉ tạo các dòng sắp hiện lên màn hình.
        let count = element(AccessibilityID.offlineJobCount, in: app)
        for _ in 0..<6 where !count.exists {
            app.swipeUp()
        }
        XCTAssertTrue(count.waitForExistence(timeout: 5), "Không thấy mục Dữ liệu offline")
        XCTAssertTrue(waitForNumber(in: count) { $0 > 0 }, "Chưa có job nào được lưu: \(count.label)")

        app.swipeUp()   // cho nút Xoá nằm trọn trên màn hình
        let clear = element(AccessibilityID.clearOfflineDataButton, in: app)
        XCTAssertTrue(clear.waitForExistence(timeout: 5))
        clear.tap()

        XCTAssertTrue(waitForNumber(in: count) { $0 == 0 }, "Số job đã lưu sau khi xoá: \(count.label)")
    }

    // MARK: - Tiện ích

    /// Mở lại app với dữ liệu lần trước, máy chủ giả lập báo mất mạng.
    @MainActor
    private func launchOffline() -> XCUIApplication {
        launchApp([LaunchArgument.demo, LaunchArgument.offline,
                   LaunchArgument.offlineStore, OfflineStoreMode.reuse.rawValue])
    }

    /// Con số trong nhãn (hoặc giá trị) của phần tử: "Job đã lưu, 30" → 30.
    @MainActor
    private func number(in element: XCUIElement) -> Int? {
        let text = element.label + " " + ((element.value as? String) ?? "")
        return Int(text.filter(\.isASCII).filter(\.isNumber))
    }

    /// Chờ tối đa `timeout` giây tới khi con số trong phần tử thoả `condition`.
    @MainActor
    private func waitForNumber(in element: XCUIElement, timeout: TimeInterval = 5, until condition: (Int) -> Bool) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        repeat {
            if let value = number(in: element), condition(value) { return true }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date.now < deadline
        return false
    }
}
