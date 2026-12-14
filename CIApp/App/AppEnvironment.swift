import SwiftUI

/// Thông tin về môi trường app đang chạy.
enum AppEnvironment {
    /// UI test mở app với `LaunchArgument.uiTesting` (xem CIAppUITests/Support/UITestCase.swift).
    static let isUITesting = ProcessInfo.processInfo.arguments.contains(LaunchArgument.uiTesting)

    /// UI test kiểm tra trợ năng mở app với `LaunchArgument.hideTabBar`: ẩn thanh tab
    /// (control của hệ thống) để audit chỉ đo nội dung của app.
    static let hidesTabBar = isUITesting && ProcessInfo.processInfo.arguments.contains(LaunchArgument.hideTabBar)

    /// Nơi lưu cài đặt mới của app (ví dụ công tắc thông báo, xem `@AppStorage(..., store:)`).
    /// Khi UI test: kho riêng mà `ServerStore.forLaunch` xoá sạch mỗi lần mở app, nên một test
    /// bật công tắc không làm thay đổi các test sau. Bình thường: UserDefaults chuẩn.
    /// Computed (không phải `static let`): Swift 6 không cho giữ object không `Sendable` trong biến
    /// toàn cục. Mỗi lần gọi tạo object mới nhưng cùng một kho dữ liệu, nên không tốn kém.
    static var settingsDefaults: UserDefaults {
        guard isUITesting, let suite = UserDefaults(suiteName: AppConfig.uiTestDefaultsSuite) else { return .standard }
        return suite
    }

    /// Tab mở sẵn khi khởi động (`LaunchArgument.tab`). Tham số dạng "-khoá giá trị" được iOS
    /// tự đưa vào UserDefaults, nên đọc bằng `UserDefaults.standard`.
    static var initialTab: AppTab {
        guard isUITesting,
              let name = UserDefaults.standard.string(forKey: LaunchArgument.tabDefaultsKey)
        else { return .jobs }
        return AppTab(rawValue: name) ?? .jobs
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
