import CIShared
import XCTest

/// Bài 19: hiệu ứng chuyển động và haptics, chạy với hiệu ứng BẬT (`LaunchArgument.animations`)
/// để video UI test trên CI (máy `flows`) thấy được: nút Build nhấp nháy khi đang gửi, huy hiệu trạng thái
/// đổi từ đang chờ → đang chạy → thành công, job mới trượt vào đầu danh sách, đổi bộ lọc.
///
/// Các UI test khác KHÔNG có tham số này nên chạy không có hiệu ứng mới: ảnh chụp và kiểm tra trợ năng
/// không bắt được khung hình đang chuyển dở (xem `MotionLevel`, docs/bai-19-animation-va-haptics.md).
///
/// Haptics (rung) KHÔNG kiểm tra được ở đây: Simulator không có Taptic Engine, và XCUITest không có
/// API đọc rung. Quy tắc "khi nào rung" được unit test (Packages/CIKit/Tests/CIFeaturesTests/FeedbackRulesTests.swift); test này
/// chỉ chạy qua các chỗ gọi `.sensoryFeedback` để chắc app không lỗi.
final class AnimationTests: UITestCase {
    @MainActor
    func testBuildFinishesWithAnimations() throws {
        // Job mới chạy 3 giây thay vì 40 (LaunchArgument.fastDemoJobs)
        let app = launchDemo([LaunchArgument.fastDemoJobs, LaunchArgument.animations])

        // Bắt đầu build: máy chủ giả lập tạo job #111 (số tiếp theo sau các job mẫu)
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        element(AccessibilityID.startBuildButton, in: app).tap()

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Không mở chi tiết job vừa tạo")
        XCTAssertTrue(app.navigationBars["#111"].exists)

        // Chờ 4 giây trong hàng đợi + 3 giây chạy; màn chi tiết tải lại mỗi 3 giây. Mỗi lần đổi trạng thái,
        // icon và chữ chuyển bằng hiệu ứng, lúc xong thì máy thật rung báo thành công.
        let succeeded = NSPredicate(format: "label == %@", "Thành công")
        expectation(for: succeeded, evaluatedWith: state)
        waitForExpectations(timeout: 30)
        // `snapshot` tự chờ hiệu ứng chạy xong trước khi chụp
        snapshot("31-hieu-ung")

        // Danh sách job tự làm mới (5 giây): job #111 trượt vào đầu danh sách
        openTab("Job", in: app)
        let newRow = element(AccessibilityID.job("j-demo-111"), in: app)
        XCTAssertTrue(newRow.waitForExistence(timeout: 20), "Job vừa build không hiện trong danh sách")

        // Đổi bộ lọc (máy thật rung kiểu "chọn"): các dòng không khớp trượt ra
        element(AccessibilityID.filterMenu, in: app).tap()
        app.buttons["Thành công"].firstMatch.tap()
        // Dòng đang trượt ra vẫn còn trong cây trợ năng một lúc: chờ nó mất hẳn, không kiểm tra ngay
        let failedRow = element(AccessibilityID.job("j-demo-107"), in: app)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: failedRow)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Job lỗi #107 vẫn còn sau khi lọc")
        XCTAssertTrue(newRow.exists, "Job #111 (thành công) phải còn sau khi lọc")
    }
}
