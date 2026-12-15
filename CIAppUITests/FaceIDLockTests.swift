import CIShared
import XCTest

/// Khoá app bằng Face ID: bật công tắc → rời app → mở lại → màn khoá → mở khoá.
///
/// Simulator trên CI chưa đăng ký khuôn mặt, nên app dùng Face ID GIẢ (`LaunchArgument.fakeBiometrics`):
/// - `match`: lần nào cũng đúng
/// - `matchOnce`: lần đầu đúng (để bật được công tắc), các lần sau đều sai
/// - `nomatch`: lần nào cũng sai
final class FaceIDLockTests: UITestCase {
    @MainActor
    func testUnlockWithMatchingFace() throws {
        let app = launchLockTest(.match)
        enableLock(in: app)

        leaveAndReturn(app)
        snapshot("18-khoa-app")

        element(AccessibilityID.unlockButton, in: app).tap()
        // Face ID đúng: màn khoá biến mất
        let isGone = NSPredicate(format: "exists == false")
        expectation(for: isGone, evaluatedWith: element(AccessibilityID.lockScreen, in: app))
        waitForExpectations(timeout: 5)

        // Mở khoá xong vẫn ở đúng màn hình cũ (tab Cài đặt), công tắc vẫn bật
        let toggle = app.switches[AccessibilityID.appLockToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
    }

    @MainActor
    func testWrongFaceKeepsAppLocked() throws {
        let app = launchLockTest(.matchOnce)
        enableLock(in: app)   // lần xác thực đầu tiên: đúng

        leaveAndReturn(app)
        element(AccessibilityID.unlockButton, in: app).tap()   // các lần sau: sai
        XCTAssertTrue(element(AccessibilityID.unlockFailed, in: app).waitForExistence(timeout: 5),
                      "Face ID sai mà màn khoá không báo thử lại")
        XCTAssertTrue(element(AccessibilityID.lockScreen, in: app).exists, "Face ID sai mà app đã mở khoá")

        // Thử lại vẫn sai: vẫn khoá
        element(AccessibilityID.unlockButton, in: app).tap()
        waitForAnimations()
        XCTAssertTrue(element(AccessibilityID.lockScreen, in: app).exists, "Face ID sai mà app đã mở khoá")
        XCTAssertTrue(element(AccessibilityID.unlockButton, in: app).exists)
    }

    /// Xác thực lúc bật công tắc không thành công: công tắc tự tắt lại, rời app không bị khoá.
    @MainActor
    func testEnablingFailsWithWrongFace() throws {
        let app = launchLockTest(.nomatch)
        let toggle = scrollToLockToggle(in: app)
        tapSwitch(toggle)

        // Lời báo dưới công tắc chỉ hiện SAU khi đã xác thực (và thất bại): chắc chắn cú chạm
        // đã bật công tắc, chứ không phải công tắc chưa từng đổi.
        XCTAssertTrue(element(AccessibilityID.appLockFailed, in: app).waitForExistence(timeout: 5),
                      "Không báo xác thực thất bại khi bật công tắc")
        XCTAssertEqual(toggle.value as? String, "0", "Xác thực sai mà công tắc vẫn bật")

        XCUIDevice.shared.press(.home)
        waitUntilInBackground(app)
        app.activate()
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertFalse(element(AccessibilityID.lockScreen, in: app).exists, "Công tắc tắt mà app vẫn bị khoá")
    }

    // MARK: - Hỗ trợ

    /// Mở app (máy chủ giả lập, tab Cài đặt) với Face ID giả.
    @MainActor
    private func launchLockTest(_ biometrics: FakeBiometrics) -> XCUIApplication {
        launchApp([LaunchArgument.demo,
                   LaunchArgument.tab, AppTab.settings.rawValue,
                   LaunchArgument.fakeBiometrics, biometrics.rawValue])
    }

    /// Mục "Bảo mật" nằm dưới mục API key: kéo lên tới khi thấy công tắc.
    /// Form chỉ tạo các dòng sắp hiện lên màn hình, nên dòng ở xa có thể CHƯA tồn tại:
    /// kéo trước rồi mới kiểm tra, không chờ `waitForExistence` ngay từ đầu.
    @MainActor
    private func scrollToLockToggle(in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(element(AccessibilityID.disconnectButton, in: app).waitForExistence(timeout: 10),
                      "Tab Cài đặt chưa hiện ra")
        let toggle = app.switches[AccessibilityID.appLockToggle]
        for _ in 0..<4 where !(toggle.exists && toggle.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Không thấy công tắc Khoá bằng Face ID")
        return toggle
    }

    /// Từ iOS 17, phần tử switch phủ cả dòng (chữ + công tắc): chạm vào mép phải, chỗ có công tắc.
    @MainActor
    private func tapSwitch(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    /// Bật "Khoá bằng Face ID". Face ID giả trả lời ngay, không có hộp thoại nào.
    @MainActor
    private func enableLock(in app: XCUIApplication) {
        let toggle = scrollToLockToggle(in: app)
        tapSwitch(toggle)
        let isOn = NSPredicate(format: "value == '1'")
        expectation(for: isOn, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        // Chờ thêm một nhịp: kết quả xác thực (giả) về sau cú chạm, công tắc có thể bị tắt lại
        waitForAnimations()
        XCTAssertEqual(toggle.value as? String, "1", "Face ID giả đúng mà công tắc bị tắt lại")
    }

    /// Về màn hình chính (app vào nền nên bị khoá) rồi mở lại app: phải thấy màn khoá.
    @MainActor
    private func leaveAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        waitUntilInBackground(app)
        app.activate()
        XCTAssertTrue(element(AccessibilityID.lockScreen, in: app).waitForExistence(timeout: 10),
                      "Mở lại app mà không thấy màn khoá")
        XCTAssertTrue(element(AccessibilityID.unlockButton, in: app).exists)
    }

    /// Chờ app rời hẳn màn hình (đã vào nền), tối đa 10 giây.
    ///
    /// Không chờ bằng vòng lặp `Thread.sleep`: XCTest nhận thay đổi `app.state` qua run loop của tiến trình
    /// test, mà `Thread.sleep` chặn run loop, nên `state` đứng yên ở `.runningForeground` dù app đã vào nền
    /// (CI run 49373621450, cả 3 test của lớp này). `XCTWaiter` vừa chờ vừa chạy run loop. Vào nền có thể là
    /// `.runningBackground` hoặc đã bị tạm dừng (`.runningBackgroundSuspended`), nên chờ "khác foreground".
    @MainActor
    private func waitUntilInBackground(_ app: XCUIApplication) {
        let inBackground = NSPredicate { _, _ in
            MainActor.assumeIsolated { app.state != .runningForeground }
        }
        let result = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: inBackground, object: nil)], timeout: 10
        )
        XCTAssertEqual(result, .completed, "App không vào nền sau khi bấm Home (state: \(app.state.rawValue))")
        // Cho SwiftUI chạy xong `.onChange(of: scenePhase)` trước khi mở lại app
        waitForAnimations()
    }
}
