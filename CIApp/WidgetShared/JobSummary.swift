import Foundation

// File trong thư mục WidgetShared/ được biên dịch vào CẢ app LẪN widget extension (xem project.yml),
// giống cách CIApp/Shared dùng chung với UI test. Extension là một chương trình riêng, không
// `import CIApp` được, nên những gì hai bên cùng cần phải nằm ở đây.
//
// File này là logic thuần (chỉ Foundation): chạy được `swift test` trên Windows (Package.swift).

/// Bản tóm tắt job mà app ghi cho widget và App Intents đọc.
///
/// Widget KHÔNG tự gọi máy chủ: API key nằm trong Keychain của app, mà chia sẻ Keychain với
/// extension cần ký app bằng tài khoản Apple Developer. Thay vào đó, mỗi lần tải danh sách job,
/// app ghi bản tóm tắt nhỏ này vào UserDefaults chung của App Group (xem JobSummaryStore.swift).
struct JobSummary: Codable, Equatable, Sendable {
    /// Job lỗi gần nhất (mới nhất trong trang job app vừa tải).
    struct Failure: Codable, Equatable, Sendable {
        let id: String
        let runNumber: Int?
        /// Tên action, ví dụ "xcode.test".
        let title: String
        /// Lý do lỗi hoặc dòng log cuối, đã bỏ emoji ở đầu.
        let message: String?

        /// "#107". Job không có số lần chạy thì dùng id.
        var label: String { runNumber.map { "#\($0)" } ?? id }
    }

    var running: Int
    var queued: Int
    var latestFailure: Failure?
    /// Lúc app tải danh sách job để làm bản tóm tắt này.
    var updatedAt: Date

    /// Quá lâu không ghi lại thì ghi lại dù số liệu không đổi, để dòng "Cập nhật lúc…" của widget
    /// không cũ quá.
    static let refreshInterval: TimeInterval = 15 * 60

    /// Cùng số liệu (không tính `updatedAt`).
    func hasSameContent(as other: JobSummary) -> Bool {
        running == other.running && queued == other.queued && latestFailure == other.latestFailure
    }

    /// Có nên ghi đè bản cũ không. App tải lại danh sách mỗi 5 giây; ghi và bảo widget vẽ lại
    /// mỗi lần như vậy là phí (iOS còn giới hạn số lần widget được vẽ lại).
    func shouldReplace(_ old: JobSummary?) -> Bool {
        guard let old else { return true }
        return !hasSameContent(as: old) || updatedAt.timeIntervalSince(old.updatedAt) >= Self.refreshInterval
    }

    /// Chạm vào widget (hoặc chạy intent "Mở job lỗi gần nhất") thì mở đâu: có job lỗi thì mở
    /// chi tiết job đó, không thì mở tab Job. Chưa có dữ liệu cũng mở tab Job.
    static func link(for summary: JobSummary?) -> DeepLink {
        guard let failure = summary?.latestFailure else { return .tab(.jobs) }
        return .job(id: failure.id)
    }

    // MARK: - Mã hoá

    /// JSON để lưu vào UserDefaults. Ngày lưu dạng số giây (mặc định của JSONEncoder),
    /// giải mã lại ra đúng giá trị cũ.
    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Dữ liệu hỏng hoặc của phiên bản cũ khác cấu trúc thì trả `nil`: widget hiện "chưa có dữ liệu"
    /// thay vì crash.
    static func decoded(from data: Data) -> JobSummary? {
        try? JSONDecoder().decode(JobSummary.self, from: data)
    }
}
