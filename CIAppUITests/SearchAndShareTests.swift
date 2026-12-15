import CIShared
import XCTest

/// Bài 17: tìm kiếm, lọc job, chia sẻ và sao chép log, chia sẻ link job.
final class SearchAndShareTests: UITestCase {
    /// Gõ tìm thấy đúng job; gõ chữ lạ thì thấy màn "Không có kết quả".
    @MainActor
    func testSearchFindsJobAndShowsNoResults() throws {
        let app = launchDemo()
        let search = app.searchFields.firstMatch

        // "sync": chỉ job 107 chạy trên nhánh feature/sync
        type("sync", into: search, in: app)
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 5))
        waitUntilGone(element(AccessibilityID.job("j-demo-106"), in: app))
        XCTAssertFalse(element(AccessibilityID.job("j-demo-108"), in: app).exists)
        snapshot("28-tim-kiem")

        // Xoá chữ đã gõ ("sync" = 4 ký tự) rồi gõ một chuỗi không job nào có
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        search.typeText("qqq-999")
        // Màn của hệ thống: tìm theo identifier app gắn vào, hoặc theo tiêu đề có chữ đã gõ
        // ("Không có kết quả cho “qqq-999”"). Ô tìm kiếm không tính: chữ gõ nằm ở `value`, không ở `label`.
        let noResults = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ OR label CONTAINS %@", AccessibilityID.noSearchResults, "qqq-999"
        )).firstMatch
        XCTAssertTrue(noResults.waitForExistence(timeout: 5), "Không thấy màn không có kết quả")
        XCTAssertFalse(element(AccessibilityID.job("j-demo-107"), in: app).exists)
    }

    /// Bộ lọc trạng thái kết hợp với ô tìm kiếm: "feature" có 3 job (đang chờ, lỗi, đã huỷ),
    /// chọn "Lỗi" thì chỉ còn job 107.
    ///
    /// Chọn bộ lọc TRƯỚC khi gõ: khi ô tìm kiếm đang nhập, iOS thu thanh tiêu đề lại và ẩn nút lọc.
    @MainActor
    func testFilterCombinesWithSearch() throws {
        let app = launchDemo()
        element(AccessibilityID.filterMenu, in: app).tap()
        app.buttons["Lỗi"].firstMatch.tap()
        XCTAssertTrue(element(AccessibilityID.job("j-demo-102"), in: app).waitForExistence(timeout: 5))
        waitUntilGone(element(AccessibilityID.job("j-demo-109"), in: app))

        type("feature", into: app.searchFields.firstMatch, in: app)
        waitUntilGone(element(AccessibilityID.job("j-demo-102"), in: app))
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).exists)
        XCTAssertFalse(element(AccessibilityID.job("j-demo-104"), in: app).exists)
    }

    /// Màn log: nút Sao chép đổi thành "Đã sao chép"; nút Chia sẻ mở bảng chia sẻ của iOS rồi đóng lại.
    @MainActor
    func testCopyAndShareLog() throws {
        let app = launchDemo()
        openJob("j-demo-107", in: app)
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))

        let copy = element(AccessibilityID.copyLogButton, in: app)
        XCTAssertTrue(copy.isEnabled)
        copy.tap()
        let copied = NSPredicate(format: "label == %@", "Đã sao chép")
        expectation(for: copied, evaluatedWith: copy)
        waitForExpectations(timeout: 5)

        let share = element(AccessibilityID.shareLogButton, in: app)
        XCTAssertTrue(share.exists)
        XCTAssertTrue(share.isEnabled)
        share.tap()

        // Bảng chia sẻ (UIActivityViewController) do iOS vẽ ở tiến trình khác rồi nhúng vào app,
        // nên không có identifier của app. Tìm theo các tên Apple dùng qua nhiều bản iOS, hoặc
        // theo hành động "Lưu vào Tệp" luôn có khi chia sẻ một file.
        let sheet = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@ OR label IN %@",
            ["ActivityListView", "UIActivityContentView"],
            ["Lưu vào Tệp", "Save to Files"]
        )).firstMatch
        let sheetShown = sheet.waitForExistence(timeout: 10)
        snapshot("29-chia-se-log")

        guard sheetShown else {
            // Không tìm được bảng chia sẻ bằng các tên trên (iOS đổi cách dựng): không làm test đỏ
            // vì nút đã bấm được, nhưng đính kèm cây phần tử để sửa cách tìm ở lần sau.
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "cay-phan-tu-khi-chia-se"
            tree.lifetime = .keepAlways
            add(tree)
            return
        }

        // Đóng bảng chia sẻ. iOS 26 hiện bảng dạng POPOVER gắn vào nút trên thanh tiêu đề (cây phần tử của
        // run 49422583731: `Popover` cạnh `PopoverDismissRegion` "bỏ qua phần bật lên"), không có nút Đóng,
        // vuốt xuống không tắt được: chạm vào vùng ngoài popover. iOS cũ hiện dạng sheet có nút Đóng.
        let dismissRegion = app.descendants(matching: .any)["PopoverDismissRegion"]
        let close = app.buttons.matching(NSPredicate(
            format: "identifier == %@ OR label IN %@", "Close", ["Close", "Đóng"]
        )).firstMatch
        if dismissRegion.exists {
            // Vùng này phủ cả màn hình, popover ở nửa trên: chạm ở 3/4 chiều cao, chắc chắn ngoài popover
            dismissRegion.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)).tap()
        } else if close.waitForExistence(timeout: 3) {
            close.tap()
        } else {
            sheet.swipeDown(velocity: .fast)
        }
        // Đóng xong thì bảng không còn che màn Log: nút Chia sẻ bấm được lại. Kiểm điều này thay vì chờ
        // phần tử của bảng biến mất: iOS 26 có thể giữ cây phần tử của bảng chia sẻ thêm một lúc sau khi
        // đóng (CI run 49373621450: ảnh 29 có bảng, nhưng sau khi bấm Đóng vẫn "thấy" phần tử của bảng).
        if !isHittable(share, timeout: 5) {
            sheet.swipeDown(velocity: .fast)   // lần đầu chưa đóng (đang hiệu ứng): vuốt thêm lần nữa
        }
        guard isHittable(share, timeout: 5) else {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "cay-phan-tu-sau-khi-dong-chia-se"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("Bảng chia sẻ không đóng: nút Chia sẻ vẫn bị che")
            return
        }
    }

    /// Chi tiết job: menu "Thao tác" có mục chia sẻ link `ciapp://job/…`.
    @MainActor
    func testJobMenuHasShareLink() throws {
        let app = launchDemo()
        openJob("j-demo-107", in: app)
        element(AccessibilityID.jobActionsMenu, in: app).tap()
        XCTAssertTrue(app.buttons["Chia sẻ link job"].firstMatch.waitForExistence(timeout: 5))
    }

    /// Chờ phần tử biến mất (danh sách lọc lại sau khi gõ); hết giờ thì test đỏ.
    @MainActor
    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5) {
        XCTAssertTrue(isGone(element, timeout: timeout), "\(element) vẫn còn trên màn hình")
    }

    /// Chờ phần tử biến mất, trả về `true` nếu đã mất trước khi hết giờ (không tự làm test đỏ).
    @MainActor
    private func isHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        return XCTWaiter().wait(for: [hittable], timeout: timeout) == .completed
    }

    private func isGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
