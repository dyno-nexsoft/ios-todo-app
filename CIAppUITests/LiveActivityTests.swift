import CIShared
import XCTest

/// Bật "Live Activity khi build" → bắt đầu build → app bắt đầu Live Activity, cập nhật rồi kết thúc nó
/// khi job xong. Test kiểm tra app không lỗi và job chạy xong.
///
/// Test KHÔNG kiểm tra màn hình khoá hay Dynamic Island: chúng thuộc SpringBoard, và XCUITest không có
/// cách ổn định để khoá Simulator rồi đọc Live Activity trên đó. Giao diện Live Activity được kiểm bằng
/// ảnh vẽ trong unit test (CIAppTests/LiveActivitySnapshotTests.swift).
final class LiveActivityTests: UITestCase {
    @MainActor
    func testBuildWithLiveActivityFinishes() throws {
        // Job mới chạy 3 giây thay vì 40 (LaunchArgument.fastDemoJobs)
        let app = launchApp([LaunchArgument.demo, LaunchArgument.fastDemoJobs,
                             LaunchArgument.tab, AppTab.settings.rawValue])
        XCTAssertTrue(element(AccessibilityID.disconnectButton, in: app).waitForExistence(timeout: 10),
                      "Tab Cài đặt chưa hiện ra")

        enableLiveActivity(in: app)

        // Bắt đầu build: máy chủ giả lập tạo job #111, app bắt đầu Live Activity cho nó
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        element(AccessibilityID.startBuildButton, in: app).tap()
        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Không mở chi tiết job vừa tạo")
        XCTAssertTrue(app.navigationBars["#111"].exists)

        // Chờ 4 giây trong hàng đợi + 3 giây chạy. Trong lúc đó RootView cập nhật Live Activity mỗi 3 giây.
        let succeeded = NSPredicate(format: "label == %@", "Thành công")
        expectation(for: succeeded, evaluatedWith: state)
        waitForExpectations(timeout: 30)

        // App vẫn chạy bình thường sau khi kết thúc Live Activity, công tắc vẫn bật
        XCTAssertEqual(app.state, .runningForeground)
        openTab("Cài đặt", in: app)
        let toggle = app.switches[AccessibilityID.liveActivityToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
    }

    /// Bật công tắc trong Cài đặt. Live Activity không có hộp thoại xin quyền như thông báo.
    @MainActor
    private func enableLiveActivity(in app: XCUIApplication) {
        let toggle = app.switches[AccessibilityID.liveActivityToggle]
        for _ in 0..<3 where !(toggle.exists && toggle.isHittable) {
            app.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "Không thấy công tắc Live Activity")
        XCTAssertEqual(toggle.value as? String, "0", "Công tắc phải tắt sẵn")
        // Từ iOS 17, phần tử switch phủ cả dòng (chữ + công tắc): chạm vào mép phải, chỗ có công tắc
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()

        let isOn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: toggle)
        if XCTWaiter.wait(for: [isOn], timeout: 5) != .completed {
            // Công tắc tự tắt lại: Live Activity bị tắt trên Simulator này (app hiện lời báo dưới công tắc).
            // Ghi lại cây phần tử để đọc trong kết quả test.
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "cay-phan-tu"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("Không bật được công tắc Live Activity")
        }
    }
}
