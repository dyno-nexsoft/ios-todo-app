import Foundation

/// Các giá trị cấu hình của app, gom một chỗ để dễ tìm và dễ đổi.
enum AppConfig {
    /// Tên "ngăn kéo" trong Keychain chứa API key.
    ///
    /// CỐ ĐỊNH và cố ý KHÔNG lấy theo Bundle ID: Sideloadly có thể đổi Bundle ID khi ký lại app,
    /// mà tên này đổi thì key người dùng đã lưu sẽ không đọc lại được. Quyền đọc Keychain do iOS
    /// kiểm soát theo chữ ký của app, không theo tên này, nên app khác biết tên cũng không đọc được.
    static let keychainService = "ciapp.api-keys"

    /// UI test dùng Keychain và UserDefaults RIÊNG, để không đụng dữ liệu thật của app.
    static let uiTestKeychainService = "ciapp.api-keys.ui-testing"
    static let uiTestDefaultsSuite = "ciapp.ui-testing"

    /// Mã nguồn của app (nút "Mã nguồn trên GitHub" trong Cài đặt).
    static let sourceCodeURL = URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!

    /// Số job mỗi lần tải (máy chủ cho phép 1–200).
    static let jobPageSize = 30

    /// Chờ tối đa cho mỗi request (giây). Máy chủ ở mạng nội bộ nên trả lời nhanh.
    static let requestTimeout: TimeInterval = 20

    /// Bao lâu tự hỏi lại máy chủ một lần (polling).
    enum Refresh {
        static let jobList: Duration = .seconds(5)
        static let jobDetail: Duration = .seconds(3)
        static let log: Duration = .seconds(2)
        static let status: Duration = .seconds(5)
    }

    /// Mục "Thống kê" của tab Máy chủ (Bài 16).
    enum Stats {
        /// Tính trên bao nhiêu job gần nhất (một lần gọi `CIAPI.jobs`).
        static let jobCount = 100
        /// Tab Máy chủ tự làm mới mỗi 5 giây, nhưng thống kê thì 1 phút mới tải lại một lần:
        /// 100 job mỗi 5 giây là quá nặng cho máy chủ, mà biểu đồ cũng ít khi đổi nhanh như vậy.
        static let refreshInterval: TimeInterval = 60
    }
}
