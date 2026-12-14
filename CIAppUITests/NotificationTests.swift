import XCTest

/// Deep link `ciapp://…`: mở thẳng một tab hoặc chi tiết job.
final class DeepLinkTests: UITestCase {
    /// `XCUIApplication.open(_:)` đưa URL cho app y như iOS làm khi người dùng chạm vào link.
    @MainActor
    func testDeepLinkOpensTabAndJob() throws {
        let app = launchDemo()

        app.open(DeepLink.tab(.build).url)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10),
                      "ciapp://build không mở tab Build")

        // Đang ở tab Build mà link chỉ tới job: chuyển sang tab Job rồi mở chi tiết job đó
        app.open(DeepLink.job(id: "j-demo-105").url)
        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "ciapp://job/… không mở chi tiết job")
        XCTAssertEqual(state.label, "Thành công")
        XCTAssertTrue(app.navigationBars["#105"].exists)
    }

    /// Job không còn trên máy chủ: báo lỗi thay vì màn hình trống.
    @MainActor
    func testDeepLinkToMissingJobShowsError() throws {
        let app = launchDemo()
        app.open(DeepLink.job(id: "j-khong-co").url)
        XCTAssertTrue(app.navigationBars["Không mở được job"].waitForExistence(timeout: 10))
    }
}

/// Bật "Báo khi job xong" → bắt đầu build → job xong thì có banner → bấm banner mở đúng job.
///
/// Banner thông báo và hộp thoại xin quyền KHÔNG thuộc app mà thuộc SpringBoard (màn hình chính
/// của iOS), nên phải tìm trong `XCUIApplication(bundleIdentifier: "com.apple.springboard")`.
final class NotificationTests: UITestCase {
    /// Computed và `@MainActor`: các lớp của XCTest như XCUIApplication chỉ được tạo trên main thread.
    @MainActor private var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    @MainActor
    func testNotificationWhenJobFinishesOpensJob() throws {
        // Job mới chạy 3 giây thay vì 40 (LaunchArgument.fastDemoJobs)
        let app = launchApp([LaunchArgument.demo, LaunchArgument.fastDemoJobs,
                             LaunchArgument.tab, AppTab.settings.rawValue])

        enableNotifications(in: app)

        // Bắt đầu build: máy chủ giả lập tạo job #111 (số tiếp theo sau các job mẫu)
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        element(AccessibilityID.startBuildButton, in: app).tap()
        XCTAssertTrue(element(AccessibilityID.jobState, in: app).waitForExistence(timeout: 10))

        // Sang tab khác: bấm banner phải tự quay về tab Job và mở đúng job
        openTab("Máy chủ", in: app)

        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "#111"))
            .firstMatch
        guard banner.waitForExistence(timeout: 30) else {
            // Ghi lại cây phần tử của SpringBoard để đọc trong kết quả test khi lỗi
            let tree = XCTAttachment(string: springboard.debugDescription)
            tree.name = "springboard"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("Không thấy banner thông báo của job #111")
            return
        }
        snapshot("16-thong-bao")
        banner.tap()

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Bấm thông báo không mở chi tiết job")
        XCTAssertEqual(state.label, "Thành công")
        XCTAssertTrue(app.navigationBars["#111"].exists)
    }

    /// Bật công tắc trong Cài đặt và đồng ý cho phép thông báo.
    @MainActor
    private func enableNotifications(in app: XCUIApplication) {
        let toggle = app.switches[AccessibilityID.notificationsToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        for _ in 0..<3 where !toggle.isHittable {
            app.swipeUp()
        }
        // Từ iOS 17, phần tử switch phủ cả dòng (chữ + công tắc), chạm vào giữa dòng có thể không
        // đổi gì. Chạm vào mép phải, chỗ có công tắc.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()

        // Hộp thoại xin quyền chỉ hiện ở lần đầu trên Simulator này (iOS nhớ lựa chọn).
        // Hộp thoại theo ngôn ngữ của Simulator (tiếng Anh trên CI), không theo ngôn ngữ của app.
        let allow = springboard.alerts.buttons
            .matching(NSPredicate(format: "label IN %@", ["Allow", "Cho phép"]))
            .firstMatch
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }

        let isOn = NSPredicate(format: "value == '1'")
        expectation(for: isOn, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
    }
}
