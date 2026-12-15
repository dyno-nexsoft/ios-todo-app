import CIShared
import XCTest

/// Bài 30: khôi phục trạng thái cửa sổ (`@SceneStorage`) và Handoff (`NSUserActivity`).
///
/// iOS chỉ trả lại `@SceneStorage` khi CHÍNH HỆ THỐNG đã tắt app (thiếu bộ nhớ, ở nền lâu). Người dùng
/// vuốt app khỏi màn hình đa nhiệm thì bản lưu bị bỏ. XCTest không có cách ép iOS "tắt app vì thiếu bộ
/// nhớ", và `terminate()` được tính là kiểu nào thì Apple không ghi rõ. Vì vậy:
///
/// - Các test chính mở app với một bản lưu giả lập (`LaunchArgument.savedScene`) rồi đi qua đúng đường
///   khôi phục của app (`AppRouter.restore`): kết quả ổn định, kiểm được cả bản lưu hỏng, job đã bị xoá,
///   máy chủ khác, bản lưu của phiên bản app mới hơn.
/// - `testSystemRestoreAfterTerminate` thử đường thật (về màn hình chính, `terminate()`, mở lại). Không
///   khôi phục thì test **skip** kèm lý do, không đỏ: đó là hành vi của iOS, không phải lỗi của app.
///
/// Handoff thật cần hai thiết bị cùng Apple ID; CI chỉ có một Simulator, nên test dựng đúng
/// `NSUserActivity` máy kia gửi sang (`LaunchArgument.handoffJob`). Xem docs/bai-30-khoi-phuc-trang-thai.md.
final class StateRestorationTests: UITestCase {
    /// Lần trước đang xem job #105: mở lại thấy ngay màn chi tiết của nó.
    @MainActor
    func testRestoresOpenJob() {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.savedScene, SavedSceneFixture.openJob.rawValue])

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Không khôi phục màn chi tiết job")
        XCTAssertTrue(app.navigationBars["#105"].waitForExistence(timeout: 5))
        XCTAssertEqual(state.label, "Thành công")
        snapshot("42-khoi-phuc-trang-thai")

        // Nút Quay lại đưa về danh sách như khi tự mở job
        app.navigationBars["#105"].buttons.firstMatch.tap()
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 5))
    }

    /// Job đã mở lần trước nay không còn trên máy chủ: về danh sách, không hiện màn lỗi.
    @MainActor
    func testDeletedJobFallsBackToList() {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.savedScene, SavedSceneFixture.deletedJob.rawValue])

        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10),
                      "Job không còn mà app không quay về danh sách")
        XCTAssertFalse(app.navigationBars["Không mở được job"].exists)
        XCTAssertFalse(element(AccessibilityID.jobState, in: app).exists)
    }

    /// Bản lưu của máy chủ khác: giữ tab Máy chủ, nhưng không mở job của máy chủ cũ.
    @MainActor
    func testOtherServerKeepsTabOnly() {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.savedScene, SavedSceneFixture.otherServer.rawValue])

        XCTAssertTrue(app.navigationBars["Máy chủ"].waitForExistence(timeout: 10), "Không khôi phục tab Máy chủ")
        openTab("Job", in: app)
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(element(AccessibilityID.jobState, in: app).exists, "Mở job của máy chủ khác")
    }

    /// Bản lưu do bản app mới hơn ghi, hoặc hỏng: bỏ qua, mở app như bình thường (không crash).
    @MainActor
    func testUnreadableStateIsIgnored() {
        for fixture in [SavedSceneFixture.newerVersion, .corrupted] {
            let app = launchApp([LaunchArgument.demo, LaunchArgument.savedScene, fixture.rawValue])
            XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10),
                          "Bản lưu \(fixture.rawValue): app không mở tab Job với danh sách job")
            XCTAssertFalse(element(AccessibilityID.jobState, in: app).exists)
            app.terminate()
        }
    }

    /// Nhận Handoff của job #105 từ máy khác lúc đang ở tab Cài đặt: chuyển sang tab Job, mở đúng job.
    @MainActor
    func testHandoffOpensJob() {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.tab, AppTab.settings.rawValue,
                             LaunchArgument.handoffJob, "j-demo-105"])

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Handoff không mở chi tiết job")
        XCTAssertEqual(state.label, "Thành công")
        XCTAssertTrue(app.navigationBars["#105"].waitForExistence(timeout: 5))
        snapshot("43-handoff")
    }

    /// Thử đường thật: mở job, về màn hình chính (iOS lưu trạng thái cửa sổ), `terminate()`, mở lại.
    ///
    /// Apple khuyên thử khôi phục trạng thái bằng cách đưa app vào nền rồi dừng nó từ Xcode, không vuốt
    /// tắt. `terminate()` của XCTest gần với cách dừng từ Xcode, nhưng tài liệu không hứa gì. Kết quả trên
    /// CI ghi lại trong docs/bai-30-khoi-phuc-trang-thai.md.
    @MainActor
    func testSystemRestoreAfterTerminate() throws {
        // Lần đầu: bản lưu giả lập hỏng = bắt đầu sạch, không lấy trạng thái các test khác để lại
        let app = launchDemo([LaunchArgument.restoreState, LaunchArgument.savedScene, SavedSceneFixture.corrupted.rawValue])
        openJob("j-demo-106", in: app)
        XCTAssertTrue(app.navigationBars["#106"].waitForExistence(timeout: 5))

        // Vào nền: SwiftUI ghi `@SceneStorage` cùng ảnh chụp của cửa sổ. Chờ một chút cho iOS lưu xong.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 3)
        app.terminate()

        // Lần hai: chỉ bật khôi phục, đọc bản iOS đã lưu
        app.launchArguments.removeAll { $0 == LaunchArgument.savedScene || $0 == SavedSceneFixture.corrupted.rawValue }
        app.launch()

        let restored = app.navigationBars["#106"].waitForExistence(timeout: 10)
        // Khôi phục hay không, app vẫn phải mở được bình thường
        XCTAssertTrue(restored || element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10),
                      "Mở lại sau terminate(): không thấy màn chi tiết cũng không thấy danh sách")
        guard restored else {
            throw XCTSkip("iOS không trả lại @SceneStorage sau terminate() trên Simulator này. Đường khôi phục của app đã được kiểm bằng bản lưu giả lập ở các test khác.")
        }
        snapshot("44-khoi-phuc-sau-terminate")
    }
}
