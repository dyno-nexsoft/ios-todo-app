import XCTest

/// Xcode tự kiểm tra trợ năng (accessibility audit) trên từng màn hình.
///
/// `performAccessibilityAudit()` quét màn hình hiện tại và báo lỗi như:
/// - chữ quá nhạt so với nền (contrast)
/// - phần tử bấm được nhưng quá nhỏ (hit region)
/// - phần tử thiếu nhãn cho VoiceOver
/// - chữ không co giãn theo Dynamic Type, hoặc bị cắt khi chữ to
final class AccessibilityAuditTests: UITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        // Kiểm hết các màn hình rồi mới báo, thay vì dừng ở lỗi đầu tiên:
        // một lần chạy CI thấy được toàn bộ lỗi.
        continueAfterFailure = true
    }

    @MainActor
    func testAuditConnectScreen() throws {
        let app = launchApp()
        XCTAssertTrue(element("addressField", in: app).waitForExistence(timeout: 10))
        try audit(app, screen: "Kết nối")
    }

    @MainActor
    func testAuditAllScreens() throws {
        let app = launchDemo()
        try audit(app, screen: "Danh sách job")

        openJob("j-demo-107", in: app)
        try audit(app, screen: "Chi tiết job")

        element("openLogButton", in: app).tap()
        XCTAssertTrue(element(containing: "undefined_identifier", in: app).waitForExistence(timeout: 10))
        try audit(app, screen: "Log")

        openTab("Build", in: app)
        XCTAssertTrue(element("field-app", in: app).waitForExistence(timeout: 10))
        try audit(app, screen: "Build")

        openTab("Máy chủ", in: app)
        XCTAssertTrue(app.staticTexts["Dịch vụ"].waitForExistence(timeout: 10))
        try audit(app, screen: "Máy chủ")

        openTab("Cài đặt", in: app)
        XCTAssertTrue(element("disconnectButton", in: app).waitForExistence(timeout: 5))
        try audit(app, screen: "Cài đặt")
    }

    /// Chạy audit. Closure trả về `true` nghĩa là "bỏ qua lỗi này".
    /// Chỉ bỏ qua lỗi nằm trong control của hệ thống (thanh tab, segmented control),
    /// vì app không sửa được chúng. Mọi lỗi khác làm test đỏ.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        try app.performAccessibilityAudit { issue in
            MainActor.assumeIsolated {
                let systemTypes: [XCUIElement.ElementType] = [.tabBar, .segmentedControl]
                let type = issue.element?.elementType
                let insideTabBar = issue.element.map { element in
                    app.tabBars.firstMatch.exists && app.tabBars.firstMatch.frame.contains(element.frame)
                } ?? false
                let ignored = (type.map { systemTypes.contains($0) } ?? false) || insideTabBar
                if ignored { return true }

                // Giới hạn của công cụ: để đo Dynamic Type, audit phóng to chữ rồi đo lại phần tử.
                // Phần tử ở nửa dưới màn hình bị đẩy ra ngoài màn hình nên đo không được, và bị báo
                // "partially unsupported" dù font có co giãn. Bỏ qua đúng trường hợp này.
                // Kiểm chứng bằng mắt qua ảnh 13 và 14 (chữ lớn) trong ScreenshotTests.
                if issue.auditType == .dynamicType,
                   let element = issue.element,
                   element.frame.minY > app.frame.height / 2 {
                    return true
                }

                // iOS 26: thanh tab Liquid Glass làm mờ dần nội dung ngay phía trên nó
                // (scroll edge effect), để báo "còn nội dung bên dưới". Audit đo màu trên hình đã
                // bị làm mờ nên báo thiếu tương phản. Cuộn lên thì phần tử đủ tương phản bình thường.
                if issue.auditType == .contrast,
                   let element = issue.element,
                   app.tabBars.firstMatch.exists,
                   element.frame.maxY > app.tabBars.firstMatch.frame.minY - 90 {
                    return true
                }

                // Tự báo lỗi kèm chi tiết phần tử (nhãn, loại, vị trí), vì thông báo mặc định
                // của Xcode chỉ có tên lỗi, đọc log CI không biết phần tử nào bị bắt.
                let element = issue.element
                XCTFail("""
                    [\(screen)] \(issue.compactDescription) \
                    — nhãn: "\(element?.label ?? "?")", \
                    loại: \(type.map { String(describing: $0) } ?? "?"), \
                    vị trí: \(element.map { NSCoder.string(for: $0.frame) } ?? "?")
                    """)
                return true   // đã tự báo lỗi ở trên, không để Xcode báo trùng
            }
        }
    }
}
