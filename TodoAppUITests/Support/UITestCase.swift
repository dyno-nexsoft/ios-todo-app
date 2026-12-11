import XCTest

/// Lớp cha cho mọi UI test: mở app, thêm việc, chờ giá trị, chụp màn hình.
/// Các bài học sau chỉ cần kế thừa lớp này và gọi `snapshot("tên")`.
class UITestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Mở app với dữ liệu tạm (in-memory).
    /// - Parameters:
    ///   - extraArguments: thêm tham số khởi động, ví dụ:
    ///     - `"-seed-sample-data"`: có sẵn 5 việc mẫu
    ///     - `"-appearance", "dark"`: ép chế độ tối (ghi đè @AppStorage("appearance"))
    ///     - `"-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"`: chữ cỡ lớn
    ///   - language: ngôn ngữ của app khi chạy test. Simulator trên CI mặc định là tiếng Anh,
    ///     nên phải ép "vi" thì các test tìm chữ tiếng Việt mới chạy đúng.
    @MainActor
    func launchApp(_ extraArguments: [String] = [], language: String = "vi") -> XCUIApplication {
        let app = XCUIApplication()
        let locale = language == "vi" ? "vi_VN" : "en_US"
        // -AppleLanguages / -AppleLocale: ghi đè ngôn ngữ và vùng cho riêng lần chạy này.
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            + extraArguments
        app.launch()
        return app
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

    /// Bấm +, gõ tiêu đề, bấm Thêm, rồi chờ dòng mới xuất hiện.
    @MainActor
    @discardableResult
    func addTodo(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["addButton"].tap()
        type(title, into: app.textFields["titleField"], in: app)
        app.buttons["saveButton"].tap()

        let row = app.buttons["todo-\(title)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        return row
    }

    /// Chờ tới khi accessibilityValue của element bằng `value`.
    @MainActor
    func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Chụp toàn màn hình Simulator.
    /// - Đính kèm vào kết quả test (.xcresult).
    /// - Nếu CI đặt biến SCREENSHOT_DIR (qua TEST_RUNNER_SCREENSHOT_DIR) thì lưu thêm file PNG
    ///   vào thư mục đó để workflow upload thành artifact.
    @MainActor
    func snapshot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)   // chờ animation chạy xong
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
}
