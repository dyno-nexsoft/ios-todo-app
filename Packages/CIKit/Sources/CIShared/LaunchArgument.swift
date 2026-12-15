import Foundation

// Module CIShared: cả app lẫn target UI test cùng phụ thuộc (xem project.yml). UI test chạy app ở
// tiến trình khác nên không `import CIApp` được, nhưng `import CIShared` thì được. App và test dùng
// chung một nguồn: gõ sai tên là trình biên dịch báo lỗi ngay, thay vì test hỏng một cách khó hiểu.

/// Tham số khởi động mà UI test truyền cho app (`XCUIApplication.launchArguments`).
public enum LaunchArgument {
    /// Chế độ test: UserDefaults và Keychain riêng, xoá sạch mỗi lần mở app.
    public static let uiTesting = "-ui-testing"
    /// Kết nối sẵn máy chủ giả lập (có job mẫu).
    public static let demo = "-demo"
    /// Ẩn thanh tab (control của hệ thống) khi kiểm tra trợ năng.
    public static let hideTabBar = "-hide-tab-bar"
    /// Mở sẵn một tab: `[LaunchArgument.tab, AppTab.build.rawValue]`.
    /// Tham số dạng "-khoá giá trị" được iOS đưa vào UserDefaults với khoá "tab".
    public static let tab = "-tab"
    public static let tabDefaultsKey = String(tab.dropFirst())
    /// Job mới trong máy chủ giả lập chạy 3 giây thay vì 40 giây, để UI test thông báo
    /// không phải chờ lâu (xem `DemoCIServer.shared`).
    public static let fastDemoJobs = "-fast-demo-jobs"
    /// Ép chế độ màu: `[LaunchArgument.appearance, "dark"]`. Ghi đè @AppStorage của Cài đặt,
    /// nên phải khớp `AppAppearance.storageKey` (unit test LaunchArgumentTests kiểm tra điều này).
    public static let appearance = "-appearance"
    /// Thay Face ID thật bằng bản giả: `[LaunchArgument.fakeBiometrics, FakeBiometrics.match.rawValue]`.
    /// Simulator trên CI chưa đăng ký khuôn mặt, gọi LAContext thật thì không bao giờ qua được.
    public static let fakeBiometrics = "-fake-biometrics"
    /// Bộ nhớ offline của UI test nằm trên đĩa thay vì trong RAM, để test "đóng app rồi mở lại":
    /// `[LaunchArgument.offlineStore, OfflineStoreMode.fresh.rawValue]` (xem `SwiftDataOfflineStore.forLaunch`).
    public static let offlineStore = "-offline-store"
    /// Máy chủ giả lập báo lỗi mất mạng cho mọi yêu cầu, để xem app hiện dữ liệu đã lưu.
    public static let offline = "-offline"
    /// Tab Job dùng `NavigationSplitView` (giao diện iPad, Bài 18) cả trên iPhone, để UI test chạy
    /// trên iPhone Simulator của CI vẫn đi qua được code của split view (xem JobSplitViewTests).
    public static let splitView = "-split-view"
    /// Bật hiệu ứng chuyển động của Bài 19 trong UI test (mặc định UI test tắt chúng để ảnh chụp và
    /// kiểm tra trợ năng không bắt được khung hình đang chuyển dở). Xem docs/bai-19-animation-va-haptics.md.
    public static let animations = "-ui-test-animations"
    /// Giả lập làm mới nền (Bài 23): app vào nền thì chờ vài giây rồi tự gọi hàm iOS sẽ gọi khi đánh
    /// thức app (`AppRefresh.handle`). Simulator không tự chạy `BGAppRefreshTask` khi UI test.
    public static let backgroundRefresh = "-ui-test-background-refresh"
    /// Giả lập chạm vào một kết quả Spotlight (Bài 23): `[LaunchArgument.spotlightResult, "j-demo-105"]`.
    /// App dựng đúng `NSUserActivity` iOS đưa cho app rồi mở nó như khi người dùng chạm thật.
    public static let spotlightResult = "-ui-test-spotlight-result"
    /// Bật khôi phục trạng thái cửa sổ (Bài 30) trong UI test. Mặc định UI test KHÔNG đọc, không ghi
    /// `@SceneStorage`: test trước để app ở màn chi tiết job mà iOS khôi phục lại ở test sau thì mọi test
    /// mong thấy danh sách job đều hỏng.
    public static let restoreState = "-ui-test-restore-state"
    /// Giả lập trạng thái iOS đã lưu cho cửa sổ (Bài 30): `[LaunchArgument.savedScene, SavedSceneFixture.openJob.rawValue]`.
    /// Test không đặt trước được `@SceneStorage`, nên app dùng bản lưu dựng sẵn này. Có tham số này thì
    /// khôi phục trạng thái được bật.
    public static let savedScene = "-ui-test-saved-scene"
    /// Giả lập nhận Handoff của một job từ máy khác (Bài 30): `[LaunchArgument.handoffJob, "j-demo-105"]`.
    /// App dựng đúng `NSUserActivity` máy kia gửi sang rồi mở nó như khi người dùng chạm vào biểu tượng Handoff.
    public static let handoffJob = "-ui-test-handoff-job"
    /// Thay mô hình AI trên máy (Foundation Models, Bài 24) bằng bản giả:
    /// `[LaunchArgument.fakeAISummary, FakeAISummary.ready.rawValue]`. Simulator trên máy ảo của CI
    /// không có Apple Intelligence, mô hình thật luôn báo không khả dụng.
    public static let fakeAISummary = "-fake-ai-summary"

    /// Giá trị đứng ngay sau `flag`: `["-fake-biometrics", "match"]` → "match".
    /// Không có `flag`, hoặc `flag` nằm cuối danh sách, thì trả về nil.
    public static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}

/// Kết quả của Face ID giả (`LaunchArgument.fakeBiometrics`). Chỉ dùng chữ cái cho giá trị:
/// iOS cũng đọc các tham số "-khoá giá trị" theo cú pháp plist, ký tự lạ dễ bị hiểu sai.
public enum FakeBiometrics: String, CaseIterable, Sendable {
    /// Lần nào cũng nhận ra khuôn mặt.
    case match
    /// Lần nào cũng sai.
    case nomatch
    /// Lần đầu đúng (để bật công tắc trong Cài đặt), các lần sau đều sai.
    case matchOnce
}

/// Cách mở bộ nhớ offline trong UI test (`LaunchArgument.offlineStore`). Không có tham số này thì
/// bộ nhớ chỉ nằm trong RAM, mỗi lần mở app là trống.
public enum OfflineStoreMode: String, CaseIterable, Sendable {
    /// File riêng của UI test, xoá sạch lúc mở app.
    case fresh
    /// File riêng của UI test, giữ nguyên dữ liệu lần mở trước.
    case reuse
}

/// Chế độ của mô hình AI giả (`LaunchArgument.fakeAISummary`, Bài 24).
public enum FakeAISummary: String, CaseIterable, Sendable {
    /// Dùng được: trả về kết quả cố định, hiện dần như stream thật.
    case ready
    /// Máy hỗ trợ nhưng chưa bật Apple Intelligence.
    case notEnabled
    /// Máy không hỗ trợ Apple Intelligence.
    case notEligible
    /// Mô hình chưa tải xong về máy.
    case modelNotReady
}

/// Trạng thái đã lưu của cửa sổ mà UI test giả lập (`LaunchArgument.savedScene`, Bài 30).
/// Bản lưu thật dựng từ đây ở `SceneRestoration.fixture` (module CIFeatures).
public enum SavedSceneFixture: String, CaseIterable, Sendable {
    /// Đang xem job #105 ở tab Job, cùng máy chủ dữ liệu mẫu.
    case openJob
    /// Đang xem một job nay đã bị xoá khỏi máy chủ.
    case deletedJob
    /// Đang ở tab Máy chủ, xem job #105, nhưng là job của một máy chủ khác.
    case otherServer
    /// Bản lưu do phiên bản app mới hơn ghi ra (người dùng cài lại bản cũ).
    case newerVersion
    /// Bản lưu hỏng, không đọc được.
    case corrupted
}
