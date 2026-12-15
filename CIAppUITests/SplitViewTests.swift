import CIShared
import UIKit
import XCTest

/// Bài 18: tab Job dùng `NavigationSplitView` trên màn hình rộng (iPad).
///
/// CI chỉ có iPhone Simulator, mà iPhone luôn hẹp nên bình thường dùng NavigationStack. Mở app với
/// `LaunchArgument.splitView` thì tab Job dùng split view cả trên iPhone: SwiftUI thu hai cột lại thành
/// một ngăn xếp, giao diện giống iPhone nhưng chạy qua đúng code chọn job, cột chi tiết, deep link của iPad.
final class JobSplitViewTests: UITestCase {
    /// Chạm vào dòng mở chi tiết; Quay lại về danh sách; deep link mở job khác.
    ///
    /// Deep link gửi lúc đang ở danh sách. Đổi job NGAY khi đang xem một job khác được kiểm trên iPad
    /// (IPadLayoutTests): split view thu gọn chỉ có trong UI test này, không cần làm khó nó thêm.
    @MainActor
    func testSplitViewOpensJobFromListAndDeepLink() throws {
        let app = launchDemo([LaunchArgument.splitView])

        openJob("j-demo-107", in: app)
        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertEqual(state.label, "Lỗi")

        // Quay lại (nút đầu tiên, bên trái thanh tiêu đề "#107"): về danh sách, chạm được vào dòng job
        let bar = app.navigationBars["#107"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "Không thấy thanh tiêu đề của job 107")
        bar.buttons.element(boundBy: 0).tap()
        let row = element(AccessibilityID.job("j-demo-107"), in: app)
        waitUntil(row, matches: "hittable == true", "Quay lại không về danh sách job")

        // Link tới job 105 (như bấm thông báo, Live Activity): mở chi tiết job đó
        app.open(DeepLink.job(id: "j-demo-105").url)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "ciapp://job/… không mở chi tiết job")
        waitUntil(state, matches: "label == 'Thành công'", "ciapp://job/… mở sai job")
    }

    /// Mở từ ngoài vào khi đang ở tab khác, tới job không còn trên máy chủ: báo lỗi, không trống trơn.
    @MainActor
    func testDeepLinkToMissingJobShowsErrorInSplitView() throws {
        // launchApp chứ không launchDemo: launchDemo chờ danh sách job, mà app mở sẵn ở tab Máy chủ
        let app = launchApp([LaunchArgument.demo, LaunchArgument.splitView,
                             LaunchArgument.tab, AppTab.status.rawValue])
        XCTAssertTrue(element(containing: "Đang chạy (", in: app).waitForExistence(timeout: 10),
                      "Tab Máy chủ chưa hiện ra")
        app.open(DeepLink.job(id: "j-khong-co").url)
        XCTAssertTrue(element(AccessibilityID.errorRow, in: app).waitForExistence(timeout: 10),
                      "Link tới job không có không hiện lỗi")
    }

    /// Tìm kiếm (Bài 17) vẫn chạy ở cột danh sách của split view.
    @MainActor
    func testSearchWorksInSplitView() throws {
        let app = launchDemo([LaunchArgument.splitView])
        // "sync": chỉ job 107 chạy trên nhánh feature/sync (giống SearchAndShareTests)
        type("sync", into: app.searchFields.firstMatch, in: app)
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 5))
        waitUntil(element(AccessibilityID.job("j-demo-106"), in: app), matches: "exists == false",
                  "Job không khớp vẫn còn trong danh sách")
    }
}

/// Bài 18 trên iPad thật sự: danh sách và chi tiết nằm cạnh nhau, chụp ảnh 30-ipad-job.
///
/// Trên iPhone (máy `flows` của CI) test tự bỏ qua (skip, không đỏ). Chạy thật ở bước "Ảnh iPad" của máy
/// `screenshots` (xem docs/bai-18-ipad.md).
final class IPadLayoutTests: UITestCase {
    /// iPad Pro 13 inch bật ngay sau loạt test iPhone trên cùng máy CI nên chậm thất thường: run 49490094021 cả test mất
    /// 223 giây (lần khác 30–60 giây) và deep link chưa đổi job sau 10 giây, chạy lại thì xanh. Chờ lâu hơn chỉ làm test
    /// chậm khi app thật sự hỏng; app chạy đúng thì điều kiện thoả ngay khi tới, không phải chờ hết.
    private let slowSimulatorTimeout: TimeInterval = 30

    @MainActor
    func testListAndDetailSideBySide() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Chỉ chạy trên iPad Simulator")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = launchDemo()
        // Chưa chọn job: cột phải nhắc chọn job
        let placeholder = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label == %@", AccessibilityID.noJobSelected, "Chọn một job"
        )).firstMatch
        XCTAssertTrue(placeholder.waitForExistence(timeout: slowSimulatorTimeout), "Không thấy màn \"Chọn một job\"")

        openJob("j-demo-107", in: app)
        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertEqual(state.label, "Lỗi")
        // Danh sách vẫn ở bên trái, chạm được, không bị màn chi tiết che
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).isHittable)
        snapshot("30-ipad-job")

        // Deep link chọn job khác: chi tiết đổi, danh sách vẫn còn
        app.open(DeepLink.job(id: "j-demo-105").url)
        waitUntil(state, matches: "label == 'Thành công'", "ciapp://job/… không đổi job đang xem",
                  timeout: slowSimulatorTimeout)
        XCTAssertTrue(element(AccessibilityID.job("j-demo-105"), in: app).isHittable)
    }
}

@MainActor
extension UITestCase {
    /// Chờ tới khi `element` thoả điều kiện (cú pháp NSPredicate), quá `timeout` giây thì test đỏ.
    func waitUntil(_ element: XCUIElement, matches condition: String, _ message: String, timeout: TimeInterval = 10) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed, message)
    }
}
