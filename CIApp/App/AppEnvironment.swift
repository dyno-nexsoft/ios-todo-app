import SwiftUI

/// Thông tin về môi trường app đang chạy.
enum AppEnvironment {
    /// UI test mở app với tham số "-ui-testing" (xem CIAppUITests/Support/UITestCase.swift).
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")

    /// UI test kiểm tra trợ năng mở app với "-hide-tab-bar": ẩn thanh tab (control của hệ thống)
    /// để audit chỉ đo nội dung của app.
    static let hidesTabBar = isUITesting && ProcessInfo.processInfo.arguments.contains("-hide-tab-bar")

    /// Tab mở sẵn khi khởi động, ví dụ "-tab build". Tham số dạng "-khoá giá trị" được iOS
    /// tự đưa vào UserDefaults, nên đọc bằng `UserDefaults.standard`.
    static var initialTab: AppTab {
        guard isUITesting, let name = UserDefaults.standard.string(forKey: "tab") else { return .jobs }
        return AppTab(rawValue: name) ?? .jobs
    }
}

extension View {
    /// Ẩn thanh tab khi UI test kiểm tra trợ năng (xem `AppEnvironment.hidesTabBar`).
    /// Đặt ở nội dung bên trong NavigationStack của từng màn hình, kể cả màn được đẩy vào sau.
    func hidesTabBarDuringAudit() -> some View {
        toolbar(AppEnvironment.hidesTabBar ? .hidden : .automatic, for: .tabBar)
    }
}
