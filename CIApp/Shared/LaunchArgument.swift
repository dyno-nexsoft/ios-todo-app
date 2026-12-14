import Foundation

// File trong thư mục Shared/ được biên dịch vào CẢ app LẪN target UI test (xem project.yml).
// App và test dùng chung một nguồn: gõ sai tên là trình biên dịch báo lỗi ngay,
// thay vì test hỏng một cách khó hiểu.

/// Tham số khởi động mà UI test truyền cho app (`XCUIApplication.launchArguments`).
enum LaunchArgument {
    /// Chế độ test: UserDefaults và Keychain riêng, xoá sạch mỗi lần mở app.
    static let uiTesting = "-ui-testing"
    /// Kết nối sẵn máy chủ giả lập (có job mẫu).
    static let demo = "-demo"
    /// Ẩn thanh tab (control của hệ thống) khi kiểm tra trợ năng.
    static let hideTabBar = "-hide-tab-bar"
    /// Mở sẵn một tab: `[LaunchArgument.tab, AppTab.build.rawValue]`.
    /// Tham số dạng "-khoá giá trị" được iOS đưa vào UserDefaults với khoá "tab".
    static let tab = "-tab"
    static let tabDefaultsKey = String(tab.dropFirst())
    /// Job mới trong máy chủ giả lập chạy 3 giây thay vì 40 giây, để UI test thông báo
    /// không phải chờ lâu (xem `DemoCIServer.shared`).
    static let fastDemoJobs = "-fast-demo-jobs"
    /// Ép chế độ màu: `[LaunchArgument.appearance, "dark"]`. Ghi đè @AppStorage của Cài đặt,
    /// nên phải khớp `AppAppearance.storageKey` (unit test LaunchArgumentTests kiểm tra điều này).
    static let appearance = "-appearance"
}
