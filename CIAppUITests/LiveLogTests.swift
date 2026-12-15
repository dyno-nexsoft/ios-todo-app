import CIShared
import XCTest

/// Bài 26: log trực tiếp của job đang chạy, và tìm chữ trong log.
///
/// Máy chủ giả lập: job 108 đang chạy, log có sẵn 13 dòng (tới "Building for Apple Watch"). Cứ 2 giây máy chủ
/// "in" thêm một dòng, nên thấy được dòng mới xuất hiện. Từ Bài 32 dòng mới đến qua luồng sự kiện (SSE) của
/// máy chủ giả lập (`DemoCIServer.jobEvents`), không còn hỏi định kỳ; thời gian vẫn như cũ.
final class LiveLogTests: UITestCase {
    /// Màn chi tiết job đang chạy: mục "Log trực tiếp" hiện dòng mới mà không phải làm gì.
    @MainActor
    func testRunningJobShowsNewLogLines() throws {
        let app = launchDemo()
        openJob("j-demo-108", in: app)

        XCTAssertTrue(element(AccessibilityID.liveLogText, in: app).waitForExistence(timeout: 5),
                      "Không thấy mục Log trực tiếp")
        // Dòng thứ 14 không có trong log ban đầu: chỉ đến sau khoảng 2 giây, qua luồng SSE (Bài 32).
        // Chữ này không có ở chỗ nào khác của màn hình (dòng cuối của job là "Building for Apple Watch").
        XCTAssertTrue(element(containing: "Building for Apple TV", in: app).waitForExistence(timeout: 15),
                      "Dòng log mới không hiện ra")
        snapshot("36-log-truc-tiep")

        // Tạm dừng cuộn rồi cuộn tiếp: nút đổi chữ, log vẫn chạy và lại cuộn tới dòng mới nhất
        let pause = element(AccessibilityID.liveLogPauseButton, in: app)
        XCTAssertEqual(pause.label, "Tạm dừng cuộn")
        pause.tap()
        waitForLabel("Tiếp tục cuộn", of: pause)
        pause.tap()
        waitForLabel("Tạm dừng cuộn", of: pause)
        XCTAssertTrue(element(containing: "Building for Apple Vision Pro", in: app).waitForExistence(timeout: 10),
                      "Log không chạy tiếp")
    }

    /// Màn Log: gõ vào ô tìm kiếm thì chỉ còn các dòng có chữ đó.
    @MainActor
    func testSearchFiltersLogLines() throws {
        let app = launchDemo()
        openJob("j-demo-107", in: app)
        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
        // Dòng gần cuối log: màn hình tự cuộn xuống cuối nên dòng này đang hiện
        let otherLine = element(containing: "Executed 214 tests", in: app)
        XCTAssertTrue(otherLine.exists)

        type("NoteStore", into: app.searchFields.firstMatch, in: app)

        // ViewModel chờ người dùng ngừng gõ 300 ms rồi mới lọc
        XCTAssertTrue(otherLine.waitForNonExistence(timeout: 5), "Dòng không khớp vẫn còn")
        XCTAssertTrue(element(containing: "NoteStoreTests.swift:88", in: app).exists)
        XCTAssertFalse(element(containing: "testMergeKeepsNewest", in: app).exists)
    }

    @MainActor
    private func waitForLabel(_ label: String, of element: XCUIElement) {
        let predicate = NSPredicate(format: "label == %@", label)
        expectation(for: predicate, evaluatedWith: element)
        waitForExpectations(timeout: 5)
    }
}
