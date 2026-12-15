import CIShared
import XCTest

/// Bài 28: bố cục phải sang trái (RTL) và ngôn ngữ giả gấp đôi độ dài (docs/bai-28-ban-dia-hoa.md).
///
/// App chỉ có tiếng Việt và tiếng Anh, cả hai viết từ trái sang phải. Không cần dịch sang tiếng Ả Rập
/// hay Do Thái để thử RTL: hai tham số khởi động của iOS ép giao diện lật ngược với ngôn ngữ hiện có.
/// Tương tự, ngôn ngữ giả làm mọi chuỗi dài gấp đôi để thấy chỗ chữ bị cắt khi dịch sang tiếng dài hơn.
/// Cả hai đều là tuỳ chọn của scheme trong Xcode (App Language → Right-to-Left Pseudolanguage,
/// Double-Length Pseudolanguage); UI test truyền thẳng tham số tương ứng.
///
/// Mọi phần tử tìm bằng accessibility identifier: chữ trên màn hình đã bị nhân đôi hoặc lật.
final class LocalizationLayoutTests: UITestCase {
    /// Ép bố cục phải sang trái cho riêng lần chạy này.
    private let rightToLeft = ["-AppleTextDirection", "YES", "-NSForceRightToLeftWritingDirection", "YES"]

    /// Mọi chuỗi tra trong String Catalog được lặp lại hai lần ("Job" → "Job Job").
    private let doubleLength = ["-NSDoubleLocalizedStrings", "YES"]

    /// Danh sách job và log khi giao diện lật: tab đầu tiên nằm bên PHẢI, log vẫn trái sang phải.
    @MainActor
    func testRightToLeftLayout() throws {
        let app = launchDemo(rightToLeft)

        // `.leading`/`.trailing` của SwiftUI tự lật; nếu code dùng vị trí cứng (.left, padding trái)
        // thì thanh tab vẫn đúng mà từng dòng sẽ lệch, nên còn phải nhìn ảnh.
        let jobsTab = tabButton("Job", in: app)
        let settingsTab = tabButton("Cài đặt", in: app)
        XCTAssertTrue(jobsTab.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsTab.exists)
        XCTAssertGreaterThan(jobsTab.frame.midX, settingsTab.frame.midX,
                             "Bố cục chưa lật: tab Job phải nằm bên phải tab Cài đặt")
        snapshot("39-rtl-danh-sach-job")

        openJob("j-demo-107", in: app)
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
        snapshot("40-rtl-log")
    }

    /// Chi tiết job khi mọi chuỗi dài gấp đôi: chữ phải xuống dòng, không bị cắt mất.
    @MainActor
    func testDoubleLengthPseudolanguage() throws {
        let app = launchDemo(doubleLength)
        openJob("j-demo-107", in: app)
        // Nút "Xem log" là chuỗi dịch được: bị nhân đôi chứng tỏ tham số có tác dụng.
        // Chỉ kiểm tra dài hơn chữ gốc, không so nguyên chuỗi (cách nối hai lần do iOS quyết định).
        let openLog = element(AccessibilityID.openLogButton, in: app)
        XCTAssertTrue(openLog.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(openLog.label.count, "Xem log".count, "Chuỗi không bị nhân đôi: \(openLog.label)")
        snapshot("41-chuoi-dai-gap-doi")
    }

    /// Nút của một tab. Thanh tab của iOS 26 không phải lúc nào cũng nằm trong `tabBars` (xem `openTab`).
    @MainActor
    private func tabButton(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let inTabBar = app.tabBars.buttons[title]
        return inTabBar.waitForExistence(timeout: 3) ? inTabBar : app.buttons[title].firstMatch
    }
}
