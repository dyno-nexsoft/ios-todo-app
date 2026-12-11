import XCTest

/// Bài 7: Xcode tự kiểm tra trợ năng (accessibility audit) trên từng màn hình.
///
/// `performAccessibilityAudit()` quét màn hình hiện tại và báo lỗi như:
/// - chữ quá nhạt so với nền (contrast)
/// - phần tử bấm được nhưng quá nhỏ (hit region)
/// - phần tử thiếu nhãn cho VoiceOver
/// - chữ không co giãn theo Dynamic Type, hoặc bị cắt khi chữ to
final class AccessibilityAuditTests: UITestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        // Kiểm hết cả 3 tab rồi mới báo, thay vì dừng ở lỗi đầu tiên:
        // một lần chạy CI thấy được toàn bộ lỗi.
        continueAfterFailure = true
    }

    @MainActor
    func testAuditAllTabs() throws {
        let app = launchApp(["-seed-sample-data"])
        XCTAssertTrue(app.buttons["todo-Học SwiftUI"].waitForExistence(timeout: 10))
        try audit(app, screen: "Việc cần làm")

        openTab("Thống kê", in: app)
        XCTAssertTrue(app.staticTexts["Tiến độ hoàn thành"].waitForExistence(timeout: 5))
        try audit(app, screen: "Thống kê")

        openTab("Cài đặt", in: app)
        XCTAssertTrue(app.staticTexts["Phiên bản"].waitForExistence(timeout: 5))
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
