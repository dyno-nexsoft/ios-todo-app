import CIMacros
import Foundation

/// Các giá trị cấu hình của app, gom một chỗ để dễ tìm và dễ đổi.
public enum AppConfig {
    /// Tên "ngăn kéo" trong Keychain chứa API key.
    ///
    /// CỐ ĐỊNH và cố ý KHÔNG lấy theo Bundle ID: Sideloadly có thể đổi Bundle ID khi ký lại app,
    /// mà tên này đổi thì key người dùng đã lưu sẽ không đọc lại được. Quyền đọc Keychain do iOS
    /// kiểm soát theo chữ ký của app, không theo tên này, nên app khác biết tên cũng không đọc được.
    public static let keychainService = "ciapp.api-keys"

    /// UI test dùng Keychain và UserDefaults RIÊNG, để không đụng dữ liệu thật của app.
    public static let uiTestKeychainService = "ciapp.api-keys.ui-testing"
    public static let uiTestDefaultsSuite = "ciapp.ui-testing"

    /// Mã nguồn của app (nút "Mã nguồn trên GitHub" trong Cài đặt). `#URL` (Bài 31) kiểm tra địa chỉ lúc
    /// biên dịch và trả `URL` không optional: gõ sai là lỗi đỏ trong Xcode, không còn dấu `!` có thể crash.
    public static let sourceCodeURL = #URL("https://github.com/dyno-nexsoft/ios-todo-app")

    /// Chính sách quyền riêng tư (nút trong Cài đặt). App Store bắt buộc có trang này: đặt cùng địa chỉ vào ô
    /// "Privacy Policy URL" trên App Store Connect (Bài 25). Nội dung: docs/chinh-sach-quyen-rieng-tu.md.
    public static let privacyPolicyURL =
        #URL("https://github.com/dyno-nexsoft/ios-todo-app/blob/main/docs/chinh-sach-quyen-rieng-tu.md")

    /// Số job mỗi lần tải (máy chủ cho phép 1–200).
    public static let jobPageSize = 30

    /// Chờ tối đa cho mỗi request (giây). Máy chủ ở mạng nội bộ nên trả lời nhanh.
    package static let requestTimeout: TimeInterval = 20

    /// Gửi tối đa chừng này request cùng lúc khi làm mới nhiều job một lượt (Bài 26, `Concurrently`).
    package static let maxConcurrentRequests = 4

    /// Bao lâu tự hỏi lại máy chủ một lần (polling).
    public enum Refresh {
        public static let jobList: Duration = .seconds(5)
        package static let jobDetail: Duration = .seconds(3)
        public static let log: Duration = .seconds(2)
        public static let status: Duration = .seconds(5)
    }

    /// Luồng sự kiện máy chủ đẩy về (Server-Sent Events, Bài 32).
    public enum Streaming {
        /// Rớt luồng thì chờ chừng này rồi nối lại; mỗi lần lỗi liền nhau chờ gấp đôi (1, 2, 4… giây).
        public static let firstRetryDelay: Duration = .seconds(1)
        /// Chờ tối đa chừng này giữa hai lần nối lại.
        public static let maxRetryDelay: Duration = .seconds(30)
        /// Nối lại hỏng chừng này lần liền (không nhận được gì) thì thôi, quay về hỏi định kỳ.
        public static let maxFailedAttempts = 3
        /// Luồng trạng thái đang chạy thì danh sách job và tab Máy chủ vẫn tải lại định kỳ để phòng
        /// lỡ sự kiện, nhưng thưa hơn nhiều: mỗi chừng này (thay vì 5 giây).
        public static let backupRefresh: Duration = .seconds(30)
    }

    /// Mục "Thống kê" của tab Máy chủ (Bài 16).
    public enum Stats {
        /// Tính trên bao nhiêu job gần nhất (một lần gọi `CIAPI.jobs`).
        public static let jobCount = 100
        /// Tab Máy chủ tự làm mới mỗi 5 giây, nhưng thống kê thì 1 phút mới tải lại một lần:
        /// 100 job mỗi 5 giây là quá nặng cho máy chủ, mà biểu đồ cũng ít khi đổi nhanh như vậy.
        package static let refreshInterval: TimeInterval = 60
    }
}
