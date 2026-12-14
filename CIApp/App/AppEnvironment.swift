import CIFeatures
import CIShared
import SwiftUI

/// Thông tin về môi trường app đang chạy.
enum AppEnvironment {
    /// UI test mở app với `LaunchArgument.uiTesting` (xem CIAppUITests/Support/UITestCase.swift).
    static let isUITesting = ProcessInfo.processInfo.arguments.contains(LaunchArgument.uiTesting)

    /// UI test kiểm tra trợ năng mở app với `LaunchArgument.hideTabBar`: ẩn thanh tab
    /// (control của hệ thống) để audit chỉ đo nội dung của app.
    static let hidesTabBar = isUITesting && ProcessInfo.processInfo.arguments.contains(LaunchArgument.hideTabBar)

    /// Tab Job luôn dùng split view, kể cả trên màn hình hẹp (`LaunchArgument.splitView`, Bài 18).
    /// Trên iPhone, `NavigationSplitView` tự thu lại thành một ngăn xếp: giao diện giống NavigationStack
    /// nhưng chạy qua đúng code chọn job, cột chi tiết, deep link của iPad.
    static let forcesSplitView = isUITesting && ProcessInfo.processInfo.arguments.contains(LaunchArgument.splitView)

    /// UI test xin bật hiệu ứng của Bài 19 (`LaunchArgument.animations`), để video CI thấy được.
    /// Không có tham số này thì UI test chạy không có các hiệu ứng đó (xem `MotionLevel`).
    static let showsAnimationsInUITest = isUITesting
        && ProcessInfo.processInfo.arguments.contains(LaunchArgument.animations)

    /// UI test giả lập iOS đánh thức app để làm mới nền (`LaunchArgument.backgroundRefresh`, Bài 23).
    static let simulatesBackgroundRefresh = isUITesting
        && ProcessInfo.processInfo.arguments.contains(LaunchArgument.backgroundRefresh)

    /// Job mà UI test giả lập chạm vào trong kết quả Spotlight (`LaunchArgument.spotlightResult`, Bài 23).
    static var spotlightJobIDForUITest: String? {
        guard isUITesting else { return nil }
        return LaunchArgument.value(after: LaunchArgument.spotlightResult, in: ProcessInfo.processInfo.arguments)
    }

    /// Job mà UI test giả lập nhận qua Handoff từ máy khác (`LaunchArgument.handoffJob`, Bài 30).
    static var handoffJobIDForUITest: String? {
        guard isUITesting else { return nil }
        return LaunchArgument.value(after: LaunchArgument.handoffJob, in: ProcessInfo.processInfo.arguments)
    }

    /// Bản lưu trạng thái cửa sổ mà UI test giả lập (`LaunchArgument.savedScene`, Bài 30), dùng thay cho
    /// bản iOS giữ trong `@SceneStorage`.
    static var savedSceneForUITest: String? {
        guard isUITesting,
              let value = LaunchArgument.value(after: LaunchArgument.savedScene, in: ProcessInfo.processInfo.arguments),
              let fixture = SavedSceneFixture(rawValue: value)
        else { return nil }
        return SceneRestoration.fixture(fixture)
    }

    /// Có lưu và khôi phục trạng thái cửa sổ không (Bài 30). Luôn có khi người dùng dùng app. UI test thì
    /// chỉ khi test xin (`LaunchArgument.restoreState` hoặc `LaunchArgument.savedScene`): iOS giữ bản lưu
    /// giữa các lần mở app trên cùng Simulator, test trước để app ở màn chi tiết job thì test sau sẽ mở
    /// ra màn đó thay vì danh sách.
    static let restoresSceneState: Bool = {
        guard isUITesting else { return true }
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains(LaunchArgument.restoreState) || arguments.contains(LaunchArgument.savedScene)
    }()

    /// Tab mở sẵn khi khởi động (`LaunchArgument.tab`). Tham số dạng "-khoá giá trị" được iOS
    /// tự đưa vào UserDefaults, nên đọc bằng `UserDefaults.standard`.
    static var initialTab: AppTab {
        guard isUITesting,
              let name = UserDefaults.standard.string(forKey: LaunchArgument.tabDefaultsKey)
        else { return .jobs }
        return AppTab(rawValue: name) ?? .jobs
    }

    /// Thứ tóm tắt log lỗi bằng AI (Bài 24). UI test mở app với `LaunchArgument.fakeAISummary` thì
    /// dùng bản giả (Simulator trên máy ảo của CI không có Apple Intelligence). Bình thường: iOS 26 trở
    /// lên dùng mô hình trên máy (Foundation Models); iOS cũ hơn thì không có, mục AI bị ẩn.
    static var logSummarizer: any LogSummarizing {
        if isUITesting,
           let value = LaunchArgument.value(after: LaunchArgument.fakeAISummary, in: ProcessInfo.processInfo.arguments),
           let mode = FakeAISummary(rawValue: value) {
            return FakeLogSummarizer(mode: mode)
        }
        if #available(iOS 26, *) {
            return FoundationModelsLogSummarizer()
        }
        return UnsupportedLogSummarizer()
    }

    /// Cách xác thực chủ máy để mở khoá app. UI test mở app với `LaunchArgument.fakeBiometrics`
    /// thì dùng Face ID giả (Simulator trên CI chưa đăng ký khuôn mặt); bình thường dùng LAContext.
    /// Đây là Dependency Injection: `AppLock` chỉ biết protocol `AppAuthenticating`, không biết bản nào.
    static var authenticator: any AppAuthenticating {
        let arguments = ProcessInfo.processInfo.arguments
        guard isUITesting,
              let value = LaunchArgument.value(after: LaunchArgument.fakeBiometrics, in: arguments),
              let mode = FakeBiometrics(rawValue: value)
        else { return BiometricAuthenticator() }
        return FakeAuthenticator(mode)
    }
}

extension View {
    /// Ẩn thanh tab khi UI test kiểm tra trợ năng (xem `AppEnvironment.hidesTabBar`).
    /// Đặt ở nội dung bên trong NavigationStack của từng màn hình, kể cả màn được đẩy vào sau.
    func hidesTabBarDuringAudit() -> some View {
        toolbar(AppEnvironment.hidesTabBar ? .hidden : .automatic, for: .tabBar)
    }
}
