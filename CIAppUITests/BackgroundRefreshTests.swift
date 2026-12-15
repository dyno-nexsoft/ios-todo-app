import CIShared
import XCTest

/// Bài 23: làm mới nền. Bật "Báo khi job xong" → bắt đầu build → rời app ngay (job còn đang chờ) →
/// banner báo job xong hiện trên màn hình chính → bấm banner mở đúng job.
///
/// Simulator KHÔNG tự chạy `BGAppRefreshTask` khi UI test (iOS tự quyết giờ chạy, và lệnh giả lập
/// `_simulateLaunchForTaskWithIdentifier` chỉ gõ được trong LLDB của Xcode). Vì vậy app mở với
/// `LaunchArgument.backgroundRefresh`: vào nền thì chờ 10 giây rồi tự gọi `AppRefresh.handle`, đúng hàm
/// iOS gọi khi đánh thức app. Test này chứng minh đường xử lý (hỏi máy chủ, so với lần thấy trước,
/// báo, mở job), KHÔNG chứng minh iOS sẽ đánh thức app lúc nào. Xem docs/bai-23-chay-nen-va-spotlight.md.
final class BackgroundRefreshTests: UITestCase {
    @MainActor
    func testBackgroundRefreshNotifiesJobFinishedWhileInBackground() throws {
        // Job mới chờ 4 giây rồi chạy 3 giây (LaunchArgument.fastDemoJobs)
        let app = launchApp([LaunchArgument.demo, LaunchArgument.fastDemoJobs, LaunchArgument.backgroundRefresh,
                             LaunchArgument.tab, AppTab.settings.rawValue])

        enableNotifications(in: app)

        // Bắt đầu build: máy chủ giả lập tạo job #111
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))
        element(AccessibilityID.startBuildButton, in: app).tap()
        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10))
        // Job phải CHƯA xong khi rời app: nếu đã xong, banner có thể là của vòng theo dõi lúc app mở
        XCTAssertNotEqual(state.label, "Thành công", "Job #111 xong trước khi rời app, test không còn ý nghĩa")

        // Về màn hình chính: app vào nền, vòng theo dõi lúc app mở dừng, chỉ còn làm mới nền
        XCUIDevice.shared.press(.home)

        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "#111"))
            .firstMatch
        guard banner.waitForExistence(timeout: 40) else {
            let tree = XCTAttachment(string: springboard.debugDescription)
            tree.name = "springboard"
            tree.lifetime = .keepAlways
            add(tree)
            XCTFail("Không thấy banner thông báo của job #111 sau lần làm mới nền")
            return
        }
        snapshot("34-lam-moi-nen")
        banner.tap()

        // App ở nền đã lâu (chờ banner tới 40 giây), iOS có thể đã tạm dừng hoặc tắt app; bấm banner thì
        // iOS mở lại. CI run 49373621450: hỏi phần tử ngay sau khi bấm báo "Lost connection to the
        // application" (tiến trình cũ không còn). Chờ app lên foreground trước: XCTest gắn lại vào tiến
        // trình đang chạy của bundle này.
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "Bấm thông báo không mở app")

        let openedState = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(openedState.waitForExistence(timeout: 10), "Bấm thông báo không mở chi tiết job")
        XCTAssertEqual(openedState.label, "Thành công")
        XCTAssertTrue(app.navigationBars["#111"].exists)
    }
}

/// Bài 23: chạm vào một job trong kết quả Spotlight thì app mở đúng job đó.
///
/// XCTest không điều khiển ổn định được ô tìm kiếm Spotlight của SpringBoard (kết quả hiện ra lúc có
/// lúc không, tuỳ lúc iOS ghi xong chỉ mục). Vì vậy app mở với `LaunchArgument.spotlightResult`: app
/// dựng đúng `NSUserActivity` iOS đưa cho app khi người dùng chạm kết quả, rồi đi qua cùng hàm của
/// `.onContinueUserActivity`. Phần ghi chỉ mục thì unit test (SpotlightTests) kiểm tra.
final class SpotlightOpenTests: UITestCase {
    @MainActor
    func testSpotlightResultOpensJob() throws {
        // Mở ở tab Cài đặt: kết quả Spotlight phải tự chuyển sang tab Job rồi mở chi tiết
        let app = launchApp([LaunchArgument.demo, LaunchArgument.tab, AppTab.settings.rawValue,
                             LaunchArgument.spotlightResult, "j-demo-105"])

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10), "Kết quả Spotlight không mở chi tiết job")
        XCTAssertEqual(state.label, "Thành công")
        XCTAssertTrue(app.navigationBars["#105"].waitForExistence(timeout: 5))
        snapshot("33-spotlight")
    }
}
