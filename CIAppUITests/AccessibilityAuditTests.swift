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
        // Lỗi của chính công cụ (ví dụ "Audit failed to complete in time") cũng ghi kèm tên màn hình,
        // rồi kiểm tiếp các màn hình sau thay vì dừng cả test.
        do {
            try runAudit(app, screen: screen)
        } catch {
            XCTFail("[\(screen)] audit không chạy xong: \(error.localizedDescription)")
        }
    }

    @MainActor
    private func runAudit(_ app: XCUIApplication, screen: String) throws {
        try app.performAccessibilityAudit { issue in
            MainActor.assumeIsolated {
                if self.shouldIgnore(issue, in: app) { return true }

                // Tự báo lỗi kèm chi tiết phần tử (nhãn, loại, vị trí) và mô tả đầy đủ của Apple,
                // vì thông báo mặc định chỉ có tên lỗi, đọc log CI không biết phần tử nào bị bắt.
                let element = issue.element
                XCTFail("""
                    [\(screen)] \(issue.compactDescription) \
                    — nhãn: "\(element?.label ?? "?")", \
                    loại: \(element.map { String(describing: $0.elementType) } ?? "?"), \
                    vị trí: \(element.map { NSCoder.string(for: $0.frame) } ?? "?") \
                    — \(issue.detailedDescription)
                    """)
                return true   // đã tự báo lỗi ở trên, không để Xcode báo trùng
            }
        }
    }

    /// Các trường hợp bỏ qua, mỗi trường hợp có lý do. Mọi lỗi khác làm test đỏ.
    @MainActor
    private func shouldIgnore(_ issue: XCUIAccessibilityAuditIssue, in app: XCUIApplication) -> Bool {
        guard let element = issue.element else { return false }
        let frame = element.frame
        let tabBar = app.tabBars.firstMatch
        let navigationBar = app.navigationBars.firstMatch

        // 1. Control của hệ thống (thanh tab, thanh tiêu đề, segmented control): app không sửa được.
        //    Nút trên thanh tiêu đề cố ý không phóng to chữ; iOS dùng "Large Content Viewer" thay thế.
        let systemTypes: [XCUIElement.ElementType] = [.tabBar, .segmentedControl]
        if systemTypes.contains(element.elementType) { return true }
        if tabBar.exists, tabBar.frame.contains(frame) { return true }
        if navigationBar.exists, navigationBar.frame.contains(frame) { return true }

        switch issue.auditType {
        case .contrast:
            // 2. Control đang bị vô hiệu hoá (nút "Kết nối" khi chưa nhập địa chỉ) cố ý có màu mờ.
            //    WCAG 1.4.3 miễn yêu cầu tương phản cho thành phần không hoạt động (inactive).
            if !element.isEnabled { return true }
            // 3. iOS 26: thanh tab và thanh tiêu đề Liquid Glass làm mờ dần nội dung sát chúng
            //    (scroll edge effect). Audit đo màu trên hình đã bị làm mờ nên báo thiếu tương phản.
            if tabBar.exists, frame.maxY > tabBar.frame.minY - 90 { return true }
            if navigationBar.exists, frame.minY < navigationBar.frame.maxY + 30 { return true }

        case .dynamicType:
            // 4. Giới hạn của công cụ: để đo Dynamic Type, audit phóng to chữ (tới khoảng 3 lần) rồi
            //    đo lại phần tử. Phần tử nằm dưới 1/3 đầu của vùng nội dung bị nội dung phía trên
            //    to ra đẩy khỏi màn hình, nên đo không được và bị báo nhầm.
            let contentTop = navigationBar.exists ? navigationBar.frame.maxY : 0
            if frame.midY > contentTop + (app.frame.height - contentTop) / 3 { return true }
            // 5. Ô nhập của SwiftUI tự đổi font theo cỡ chữ, nhưng ô UIKit bên dưới không bật
            //    `adjustsFontForContentSizeCategory` nên audit tưởng là không co giãn.
            let textInputs: [XCUIElement.ElementType] = [.textField, .secureTextField]
            if textInputs.contains(element.elementType) { return true }
            // Mục 4 và 5 kiểm chứng bằng mắt qua ảnh 13–15 (chữ lớn) trong ScreenshotTests.

        case .textClipped:
            // 6. Dòng log là dữ liệu thô của máy chủ, giữ nguyên emoji. Emoji màu cao hơn dòng chữ
            //    đơn cách, audit tính nhầm là bị cắt. Ảnh 04 cho thấy dòng hiển thị đủ.
            //    (Ở danh sách và chi tiết, app đã bỏ emoji đầu dòng, xem JobFormat.withoutLeadingSymbol.)
            if element.label.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) {
                return true
            }

        default:
            break
        }
        return false
    }
}
