import CIShared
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
        XCTAssertTrue(element(AccessibilityID.addressField, in: app).waitForExistence(timeout: 10))
        try audit(app, screen: "Kết nối")
    }

    /// Danh sách job → chi tiết → log.
    ///
    /// `LaunchArgument.hideTabBar`: ẩn thanh tab Liquid Glass. Đó là control của hệ thống, và các lỗi tương
    /// phản của nó (chữ nhỏ trên nền kính trong suốt) không chỉ ra phần tử nào nên không lọc được.
    @MainActor
    func testAuditJobScreens() throws {
        let app = launchDemo([LaunchArgument.hideTabBar])
        try audit(app, screen: "Danh sách job")

        openJob("j-demo-107", in: app)
        try audit(app, screen: "Chi tiết job")

        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
        try audit(app, screen: "Log")
    }

    /// Các tab còn lại. Thanh tab bị ẩn nên mở thẳng từng tab bằng `LaunchArgument.tab`.
    @MainActor
    func testAuditOtherTabs() throws {
        // ready: identifier hoặc nhãn của một phần tử cho biết màn hình đã hiện xong
        let screens: [(tab: AppTab, name: String, ready: String)] = [
            (.build, "Build", AccessibilityID.field("branch")),
            (.status, "Máy chủ", "Đang chạy (1)"),
            (.settings, "Cài đặt", AccessibilityID.disconnectButton),
        ]
        for screen in screens {
            let app = launchApp([LaunchArgument.demo, LaunchArgument.hideTabBar,
                                 LaunchArgument.tab, screen.tab.rawValue])
            // Chờ phần tử có identifier HOẶC nhãn bằng `ready` (nút có identifier, chữ thì theo nhãn)
            let ready = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier == %@ OR label == %@", screen.ready, screen.ready))
                .firstMatch
            XCTAssertTrue(ready.waitForExistence(timeout: 10), "Màn \(screen.name) chưa hiện ra")
            try audit(app, screen: screen.name)
            app.terminate()
        }
    }

    /// Mục "Thống kê" ở cuối tab Máy chủ (Bài 16, biểu đồ Swift Charts). Audit chỉ kiểm phần đang
    /// hiện trên màn hình, nên phải cuộn xuống cho biểu đồ hiện ra rồi mới kiểm.
    @MainActor
    func testAuditStatsCharts() throws {
        let app = launchApp([LaunchArgument.demo, LaunchArgument.hideTabBar,
                             LaunchArgument.tab, AppTab.status.rawValue])
        XCTAssertTrue(element(containing: "Đang chạy (", in: app).waitForExistence(timeout: 10),
                      "Màn Máy chủ chưa hiện ra")
        scrollTo(AccessibilityID.durationChart, in: app)
        scrollTo(AccessibilityID.dailyChart, in: app)
        try audit(app, screen: "Thống kê")
    }

    /// Chạy audit. Closure trả về `true` nghĩa là "bỏ qua lỗi này".
    /// Chỉ bỏ qua lỗi nằm trong control của hệ thống (thanh tab, segmented control),
    /// vì app không sửa được chúng. Mọi lỗi khác làm test đỏ.
    @MainActor
    private func audit(_ app: XCUIApplication, screen: String) throws {
        // Lỗi của chính công cụ (ví dụ "Audit failed to complete in time" khi máy CI chậm) không phải lỗi
        // của app: chạy lại một lần. Lần hai vẫn lỗi thì báo kèm tên màn hình, rồi kiểm tiếp các màn hình
        // sau thay vì dừng cả test. Lỗi trợ năng thật được báo bằng XCTFail trong runAudit, không ném ra
        // đây, nên không bị lần chạy lại che mất.
        var toolError: Error?
        for _ in 1...2 {
            waitForAnimations()
            do {
                try runAudit(app, screen: screen)
                return
            } catch {
                toolError = error
            }
        }
        XCTFail("[\(screen)] audit không chạy xong sau 2 lần: \(toolError?.localizedDescription ?? "?")")
    }

    @MainActor
    private func runAudit(_ app: XCUIApplication, screen: String) throws {
        try app.performAccessibilityAudit { issue in
            MainActor.assumeIsolated {
                if self.shouldIgnore(issue, screen: screen, in: app) { return true }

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

    // Mỗi nhánh là một quy tắc bỏ qua có giải thích riêng, nên hàm dài và nhiều nhánh.
    /// Các trường hợp bỏ qua, mỗi trường hợp có lý do. Mọi lỗi khác làm test đỏ.
    @MainActor
    // swiftlint:disable:next cyclomatic_complexity
    private func shouldIgnore(_ issue: XCUIAccessibilityAuditIssue, screen: String, in app: XCUIApplication) -> Bool {
        guard let element = issue.element else {
            // 8. "Text clipped" KHÔNG chỉ ra phần tử nào. Mọi chữ app vẽ (SwiftUI Text) đều là phần
            //    tử trợ năng nên audit luôn chỉ ra được; lỗi không kèm phần tử đến từ phần UIKit của
            //    hệ thống mà app không chạm tới (nhiều khả năng là thanh điều hướng của màn chi tiết).
            //    Bằng chứng: cùng một code lúc qua lúc đỏ (từ Bài 8, cả trên nhánh PR lẫn main), và đổi
            //    nhãn nút hay chờ chuyển cảnh chỉ làm lỗi hiếm đi chứ không hết. Chữ cỡ lớn của màn
            //    chi tiết vẫn được kiểm bằng mắt qua ảnh 14 trong ScreenshotTests.
            if issue.auditType == .textClipped { return true }
            // 9. Chữ KHÔNG thuộc phần tử trợ năng nào: audit tìm ra bằng cách đọc chữ trên ảnh chụp màn hình,
            //    nên không chỉ ra được phần tử. Ở hai màn sau, nguồn của chữ đó app không làm phần tử được:
            //    - "Thống kê": nhãn trên trục của Swift Charts là phần vẽ của biểu đồ. Dữ liệu đã có cho
            //      VoiceOver: mỗi cột có nhãn và giá trị riêng (BuildStatsSection, `.accessibilityLabel`/
            //      `.accessibilityValue`), nên chữ trên trục không cần là phần tử riêng.
            //    - "Chi tiết job": thanh tab Liquid Glass của iOS 26 phản chiếu mờ nội dung cuộn bên dưới
            //      (thấy ở đáy ảnh 03); phần phản chiếu là chữ không có phần tử.
            //    Chỉ bỏ qua 3 loại có thể sinh ra từ chữ đọc trên ảnh (chữ không có phần tử, Dynamic Type,
            //    tương phản), chỉ ở hai màn này. Ảnh 26, 27 (biểu đồ) và 03, 14 (chi tiết,
            //    chữ lớn) kiểm bằng mắt. Lỗi không chỉ ra phần tử ở màn khác, hay loại khác, vẫn làm test đỏ.
            let fromScreenText: [XCUIAccessibilityAuditType] = [.elementDetection, .dynamicType, .contrast]
            return ["Thống kê", "Chi tiết job"].contains(screen) && fromScreenText.contains(issue.auditType)
        }
        let frame = element.frame
        let tabBar = app.tabBars.firstMatch
        let navigationBar = app.navigationBars.firstMatch

        // 1. Control của hệ thống (thanh tab, thanh tiêu đề, segmented control, ô tìm kiếm của
        //    `.searchable`): app không sửa được. Nút trên thanh tiêu đề cố ý không phóng to chữ;
        //    iOS dùng "Large Content Viewer" thay thế. Ô tìm kiếm (Bài 17) thường nằm trong khung
        //    thanh tiêu đề; ghi rõ loại `.searchField` để không phụ thuộc cách iOS 26 xếp khung đó.
        let systemTypes: [XCUIElement.ElementType] = [.tabBar, .segmentedControl, .searchField]
        if systemTypes.contains(element.elementType) { return true }
        if tabBar.exists, tabBar.frame.contains(frame) { return true }
        if navigationBar.exists, navigationBar.frame.contains(frame) { return true }

        // 7. Dòng log (màn Log) là output thô của máy: đường dẫn file như "SyncServiceTests.swift:42"
        //    bị báo "Label not human-readable". Log lại có hàng chục dòng chữ nhỏ xếp sát nhau,
        //    phóng to 3 lần thì cả dòng ở giữa màn hình cũng bị đẩy ra ngoài (giới hạn như mục 4).
        //    Font log là kiểu chữ chuẩn `.caption.monospaced()` nên vẫn co giãn theo cỡ chữ.
        //    Chỉ bỏ qua 2 loại này; tương phản và chữ bị cắt vẫn được kiểm tra như thường.
        if [.dynamicType, .sufficientElementDescription].contains(issue.auditType)
            || issue.compactDescription.contains("human-readable") {
            let log = app.descendants(matching: .any)[AccessibilityID.logText].firstMatch
            if element.identifier == AccessibilityID.logText { return true }
            if log.exists, log.frame.contains(frame) { return true }
        }

        switch issue.auditType {
        case .contrast:
            // 2. Control đang bị vô hiệu hoá (nút "Kết nối" khi chưa nhập địa chỉ) cố ý có màu mờ.
            //    WCAG 1.4.3 miễn yêu cầu tương phản cho thành phần không hoạt động (inactive).
            if !element.isEnabled { return true }
            // 3. iOS 26: thanh tab và thanh tiêu đề Liquid Glass làm mờ dần nội dung sát chúng
            //    (scroll edge effect). Audit đo màu trên hình đã bị làm mờ nên báo thiếu tương phản.
            //    Ẩn thanh tab (`-hide-tab-bar`) thì mép dưới màn hình vẫn có vùng mờ đó. Thanh tab ẩn vẫn
            //    "exists", khung nằm dưới mép màn hình (CI báo chữ "Lỗi" của chú thích ở y≈764 trên máy cao
            //    852 điểm): lấy mép nào cao hơn, thanh tab hay đáy màn hình.
            //    Màn đã cuộn (`scrolledScreens`): nội dung luôn chạy dưới mép dưới, vùng mờ iOS 27 cao hơn. Cùng
            //    code, chữ "Tỉ lệ thành công" của Thống kê từng bị báo ở đáy khung y≈721 trên máy cao 844 điểm.
            let bottomEdge = min(tabBar.exists ? tabBar.frame.minY : .infinity, app.frame.maxY)
            let fadeHeight: CGFloat = scrolledScreens.contains(screen) ? 140 : 90
            if frame.maxY > bottomEdge - fadeHeight { return true }
            if isUnderNavigationBarEdge(frame, navigationBar) { return true }

        case .dynamicType:
            // 4. Giới hạn của công cụ: để đo Dynamic Type, audit phóng to chữ (tới khoảng 3 lần) rồi
            //    đo lại phần tử. Phần tử nằm dưới 1/3 đầu của vùng nội dung bị nội dung phía trên
            //    to ra đẩy khỏi màn hình, nên đo không được và bị báo nhầm.
            if isBelowFirstThird(frame, in: app, below: navigationBar) { return true }
            // 4d. Màn đã cuộn xuống (`scrolledScreens`): mục 4 chỉ đúng khi trang ở đầu. Trang đã cuộn thì nội
            //     dung phía TRÊN màn hình (đã cuộn qua) cũng to ra và đẩy mọi chữ đang thấy đi, kể cả chữ ở 1/3 đầu.
            //     Bằng chứng: cùng code, mỗi lượt CI mục Thống kê báo một nhóm chữ khác nhau (chú thích màu, tiêu đề
            //     và dòng mô tả biểu đồ), tuỳ trang dừng cuộn ở đâu; lượt khác thì không báo gì. Chữ của mục này
            //     là `Text` font chuẩn, đã kiểm bằng mắt ở cỡ chữ trợ năng lớn nhất (Bài 33).
            if scrolledScreens.contains(screen) { return true }
            // 4c. Chữ nằm trong vùng mờ dưới thanh tiêu đề (mục 3): audit đọc chữ trên hình đã bị làm mờ nên
            //     không đo được cỡ chữ. Ở chỗ khác trên màn hình, cùng dòng chữ đó không bị báo.
            if isUnderNavigationBarEdge(frame, navigationBar) { return true }
            // 5. Ô nhập của SwiftUI tự đổi font theo cỡ chữ, nhưng ô UIKit bên dưới không bật
            //    `adjustsFontForContentSizeCategory` nên audit tưởng là không co giãn.
            let textInputs: [XCUIElement.ElementType] = [.textField, .secureTextField]
            if textInputs.contains(element.elementType) { return true }
            // Mục 4 và 5 kiểm chứng bằng mắt qua ảnh 13–15 (chữ lớn) trong ScreenshotTests.

        case .textClipped:
            // 4b. Cùng giới hạn với mục 4 khi audit báo chữ "may be clipped at larger Dynamic Type sizes": lỗi
            //     đo lúc phóng to chữ. Bằng chứng: "Kết quả theo ngày" (màn Thống kê, Text thường, không
            //     lineLimit, không khung cố định) bị báo ở một lượt CI nhưng không bị báo ở lượt khác với cùng
            //     code. Màn đã cuộn thì áp dụng ở mọi vị trí (mục 4d). Chữ bị cắt ở cỡ chữ hiện tại (không có
            //     câu này) vẫn làm test đỏ.
            if issue.detailedDescription.contains("larger Dynamic Type sizes"),
               isBelowFirstThird(frame, in: app, below: navigationBar) || scrolledScreens.contains(screen) {
                return true
            }
            // 6. Dòng log là dữ liệu thô của máy chủ, giữ nguyên emoji. Emoji màu cao hơn dòng chữ
            //    đơn cách, audit tính nhầm là bị cắt. Ảnh 04 cho thấy dòng hiển thị đủ.
            //    (Ở danh sách và chi tiết, app đã bỏ emoji đầu dòng, xem JobFormat.withoutLeadingSymbol.)
            if element.label.unicodeScalars.contains(where: \.properties.isEmojiPresentation) {
                return true
            }
            // 10. Nút dạng Label (biểu tượng + chữ) có chữ tiếng Việt mang dấu chồng (ỗ, ắ, ả, ã…): dấu nhô
            //     lên cao hơn khung dòng chữ nên audit đoán là bị cắt. Ảnh 01 ("Chọn ảnh có mã QR") và 03
            //     ("Tóm tắt lỗi bằng AI") cho thấy chữ hiện đủ. Chỉ bỏ qua đúng hai nút này
            //     (theo identifier của nút, hoặc nhãn: audit chỉ ra phần tử chữ bên trong nút, có thể không mang
            //     identifier); nút khác bị báo cắt chữ vẫn làm test đỏ.
            let checkedLabelButtons = [AccessibilityID.pickQRPhotoButton, AccessibilityID.aiSummaryButton]
            let checkedLabels = ["Chọn ảnh có mã QR", "Tóm tắt lỗi bằng AI"]
            if checkedLabelButtons.contains(element.identifier) || checkedLabels.contains(element.label) {
                return true
            }

        default:
            break
        }
        return false
    }

    /// Màn hình mà test cuộn xuống trước khi audit (mục 3, 4d, 4b): đo lúc phóng to chữ và đo vùng mờ ở mép dưới
    /// không còn tin được ở mọi vị trí trên màn hình.
    private let scrolledScreens: Set<String> = ["Thống kê"]

    /// Vùng mờ (scroll edge effect) ngay dưới thanh tiêu đề. iOS 27 làm vùng này cao hơn iOS 26: mục Thống kê
    /// (Bài 16) cuộn tới đáy trang thì dòng "Thời gian chạy trung bình" nằm cách đáy thanh tiêu đề khoảng
    /// 60–70 điểm, bị báo thiếu tương phản và Dynamic Type, dù cùng dòng đó ở giữa màn hình không bị báo.
    /// Trước đây ngưỡng là 30 điểm (iOS 26).
    @MainActor
    private func isUnderNavigationBarEdge(_ frame: CGRect, _ navigationBar: XCUIElement) -> Bool {
        navigationBar.exists && frame.minY < navigationBar.frame.maxY + 80
    }

    /// Phần tử nằm dưới 1/3 đầu của vùng nội dung (dưới thanh tiêu đề nếu có): khi audit phóng to chữ để đo,
    /// nội dung phía trên to ra đẩy phần tử này khỏi màn hình (mục 4, 4b).
    @MainActor
    private func isBelowFirstThird(_ frame: CGRect, in app: XCUIApplication, below navigationBar: XCUIElement) -> Bool {
        let contentTop = navigationBar.exists ? navigationBar.frame.maxY : 0
        return frame.midY > contentTop + (app.frame.height - contentTop) / 3
    }
}
