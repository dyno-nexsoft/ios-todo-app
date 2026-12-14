import CIShared
import XCTest

/// Lớp cha cho mọi UI test: mở app, tìm phần tử, gõ chữ, chụp màn hình.
/// Các test chỉ cần kế thừa lớp này và gọi `launchDemo()`, `snapshot("tên")`.
class UITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Mở app ở chế độ test: UserDefaults và Keychain riêng, xoá sạch mỗi lần mở.
    /// - Parameters:
    ///   - extraArguments: thêm tham số khởi động, ví dụ:
    ///     - `LaunchArgument.demo`: kết nối sẵn máy chủ giả lập (có job mẫu)
    ///     - `LaunchArgument.appearance, "dark"`: ép chế độ tối (ghi đè lựa chọn trong Cài đặt)
    ///     - `"-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"`: chữ cỡ lớn
    ///   - language: ngôn ngữ của app khi chạy test. Simulator trên CI mặc định là tiếng Anh,
    ///     nên phải ép "vi" thì các test tìm chữ tiếng Việt mới chạy đúng.
    @MainActor
    func launchApp(_ extraArguments: [String] = [], language: String = "vi") -> XCUIApplication {
        let app = XCUIApplication()
        let locale = language == "vi" ? "vi_VN" : "en_US"
        // -AppleLanguages / -AppleLocale: ghi đè ngôn ngữ và vùng cho riêng lần chạy này.
        app.launchArguments = [LaunchArgument.uiTesting, "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            + extraArguments
        app.launch()
        return app
    }

    /// Mở app đã kết nối máy chủ giả lập, chờ danh sách job hiện ra.
    @MainActor
    func launchDemo(_ extraArguments: [String] = [], language: String = "vi") -> XCUIApplication {
        let app = launchApp([LaunchArgument.demo] + extraArguments, language: language)
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10),
                      "Danh sách job demo không hiện ra")
        return app
    }

    /// Tìm phần tử theo accessibilityIdentifier, không quan tâm loại (nút, ô, chữ…).
    @MainActor
    func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Tìm phần tử có nhãn CHỨA đoạn chữ `text` (dòng log, thông báo lỗi dài…).
    @MainActor
    func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text))
            .firstMatch
    }

    /// Mở chi tiết một job trong danh sách.
    @MainActor
    func openJob(_ id: String, in app: XCUIApplication) {
        let row = element(AccessibilityID.job(id), in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(element(AccessibilityID.jobState, in: app).waitForExistence(timeout: 5))
    }

    /// Chuyển sang tab có tên `title`.
    @MainActor
    func openTab(_ title: String, in app: XCUIApplication) {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.waitForExistence(timeout: 3) {
            tabBarButton.tap()
        } else {
            app.buttons[title].firstMatch.tap()
        }
    }

    /// Simulator mới tinh hiện màn giới thiệu "vuốt để gõ" ở lần đầu mở bàn phím.
    /// Nếu thấy nút Continue của màn đó thì bấm để đóng, tránh che ảnh chụp.
    @MainActor
    func dismissKeyboardTipIfNeeded(in app: XCUIApplication) {
        // Màn này thuộc bàn phím, có thể hiện bằng tiếng Anh hoặc tiếng Việt tuỳ ngôn ngữ.
        let continueButton = app.buttons
            .matching(NSPredicate(format: "label IN %@", ["Continue", "Tiếp tục"]))
            .firstMatch
        if continueButton.waitForExistence(timeout: 1.5) {
            continueButton.tap()
        }
    }

    /// Bấm vào ô nhập, đóng màn giới thiệu bàn phím nếu có, rồi gõ chữ.
    @MainActor
    func type(_ text: String, into field: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        dismissKeyboardTipIfNeeded(in: app)
        field.typeText(text)
    }

    /// Chờ hiệu ứng chuyển màn hình chạy xong.
    ///
    /// `waitForExistence` trả về ngay khi phần tử XUẤT HIỆN, lúc màn hình mới còn đang trượt vào.
    /// Chụp ảnh hay kiểm tra trợ năng ngay lúc đó sẽ thấy thanh điều hướng đang co giãn dở dang
    /// (audit báo "Text clipped" lúc có lúc không).
    @MainActor
    func waitForAnimations() {
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Chụp toàn màn hình Simulator.
    /// - Đính kèm vào kết quả test (.xcresult).
    /// - Nếu CI đặt biến SCREENSHOT_DIR (qua TEST_RUNNER_SCREENSHOT_DIR) thì lưu thêm file PNG
    ///   vào thư mục đó để workflow upload thành artifact.
    @MainActor
    func snapshot(_ name: String) {
        waitForAnimations()
        let shot = XCUIScreen.main.screenshot()

        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    // MARK: - Thông báo (NotificationTests, BackgroundRefreshTests)

    /// SpringBoard: màn hình chính của iOS, nơi hiện banner thông báo và hộp thoại xin quyền.
    /// Computed và `@MainActor`: các lớp của XCTest như XCUIApplication chỉ được tạo trên main thread.
    @MainActor var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    /// Bật công tắc trong Cài đặt và đồng ý cho phép thông báo.
    @MainActor
    func enableNotifications(in app: XCUIApplication) {
        let toggle = app.switches[AccessibilityID.notificationsToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        for _ in 0..<3 where !toggle.isHittable {
            app.swipeUp()
        }
        // Từ iOS 17, phần tử switch phủ cả dòng (chữ + công tắc), chạm vào giữa dòng có thể không
        // đổi gì. Chạm vào mép phải, chỗ có công tắc.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()

        // Hộp thoại xin quyền chỉ hiện ở lần đầu trên Simulator này (iOS nhớ lựa chọn).
        // Hộp thoại theo ngôn ngữ của Simulator (tiếng Anh trên CI), không theo ngôn ngữ của app.
        let allow = springboard.alerts.buttons
            .matching(NSPredicate(format: "label IN %@", ["Allow", "Cho phép"]))
            .firstMatch
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }

        let isOn = NSPredicate(format: "value == '1'")
        expectation(for: isOn, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }
}
