import CIShared
import XCTest

/// Bài 24: tóm tắt log lỗi bằng AI trên máy (Foundation Models).
///
/// Simulator trên máy ảo macOS của GitHub Actions không có Apple Intelligence: mô hình thật báo
/// không khả dụng. Nên màn kết quả được chụp bằng bản giả (`LaunchArgument.fakeAISummary`), còn
/// mô hình thật chỉ được kiểm là app không crash và hiện đúng một trong các trạng thái hợp lệ.
final class AISummaryTests: UITestCase {
    /// Bản giả dùng được: bấm nút, kết quả hiện dần rồi đủ cả tóm tắt, bước lỗi, gợi ý sửa.
    @MainActor
    func testSummarizesFailedJobWithFakeModel() throws {
        let app = launchDemo([LaunchArgument.fakeAISummary, FakeAISummary.ready.rawValue])
        openJob("j-demo-107", in: app)

        let button = element(AccessibilityID.aiSummaryButton, in: app)
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Không thấy nút Tóm tắt lỗi bằng AI")
        button.tap()

        // Tóm tắt là trường sinh ra đầu tiên. Dòng "Đang tóm tắt…" nằm ở đầu mục (luôn trên màn
        // hình) và biến mất khi stream xong. Không chờ nút "Tóm tắt lại" ở cuối mục: List chỉ tạo các
        // dòng đang hiện, dòng nằm dưới mép màn hình thì UI test không thấy.
        let result = element(AccessibilityID.aiSummaryResult, in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 10), "Kết quả không hiện ra")
        XCTAssertTrue(element(AccessibilityID.aiSummaryProgress, in: app).waitForNonExistence(timeout: 10),
                      "Stream không chạy xong")
        XCTAssertTrue(result.label.contains("2 trong 214 test"), "Tóm tắt sai: \(result.label)")
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).exists, "Thiếu nguyên nhân có thể")
        XCTAssertFalse(button.exists)
        snapshot("35-ai-tom-tat")

        // Cuộn xuống: gợi ý sửa và nút "Tóm tắt lại" ở cuối mục
        let again = element(AccessibilityID.aiSummaryAgainButton, in: app)
        for _ in 0..<3 where !again.exists {
            app.swipeUp()
        }
        XCTAssertTrue(again.exists, "Không thấy nút Tóm tắt lại")
        XCTAssertTrue(element(containing: "NoteStore", in: app).exists, "Thiếu gợi ý sửa")
    }

    /// Máy hỗ trợ nhưng chưa bật Apple Intelligence: không có nút, có lời giải thích.
    @MainActor
    func testExplainsWhenAppleIntelligenceIsOff() throws {
        let app = launchDemo([LaunchArgument.fakeAISummary, FakeAISummary.notEnabled.rawValue])
        openJob("j-demo-107", in: app)

        let explanation = element(AccessibilityID.aiSummaryUnavailable, in: app)
        XCTAssertTrue(explanation.waitForExistence(timeout: 5))
        XCTAssertTrue(explanation.label.contains("Apple Intelligence"), "Lời giải thích sai: \(explanation.label)")
        XCTAssertFalse(element(AccessibilityID.aiSummaryButton, in: app).exists)
    }

    /// Máy không hỗ trợ Apple Intelligence: ẩn cả mục, màn chi tiết vẫn bình thường.
    @MainActor
    func testHidesSectionWhenDeviceIsNotEligible() throws {
        let app = launchDemo([LaunchArgument.fakeAISummary, FakeAISummary.notEligible.rawValue])
        openJob("j-demo-107", in: app)

        XCTAssertTrue(element(AccessibilityID.openLogButton, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element(AccessibilityID.aiSummaryButton, in: app).exists)
        XCTAssertFalse(element(AccessibilityID.aiSummaryUnavailable, in: app).exists)
        XCTAssertFalse(app.staticTexts["Tóm tắt bằng AI"].exists)
    }

    /// Mô hình THẬT của Simulator: trên CI gần như chắc chắn không khả dụng. Trạng thái nào cũng
    /// được (nút, lời giải thích hoặc ẩn), miễn app không crash; đính kèm trạng thái để xem trên CI.
    /// Không bấm nút nếu có: mô hình thật chạy lâu và kết quả không cố định.
    @MainActor
    func testRealModelAvailabilityDoesNotCrash() throws {
        let app = launchDemo()
        openJob("j-demo-107", in: app)
        XCTAssertTrue(element(AccessibilityID.openLogButton, in: app).waitForExistence(timeout: 5))

        let state: String
        if element(AccessibilityID.aiSummaryButton, in: app).exists {
            state = "Dùng được: có nút Tóm tắt lỗi bằng AI"
        } else if element(AccessibilityID.aiSummaryUnavailable, in: app).exists {
            state = "Chưa dùng được: \(element(AccessibilityID.aiSummaryUnavailable, in: app).label)"
        } else {
            state = "Ẩn (máy không hỗ trợ Apple Intelligence)"
        }
        let attachment = XCTAttachment(string: state)
        attachment.name = "trang-thai-mo-hinh-ai-that"
        attachment.lifetime = .keepAlways
        add(attachment)

        // Các phần khác của màn chi tiết vẫn chạy: mở được log
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(app.state, .runningForeground)
    }
}
