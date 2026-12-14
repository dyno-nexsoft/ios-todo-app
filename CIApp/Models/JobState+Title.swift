import Foundation

// Tách khỏi Job.swift: `LocalizedStringResource` chỉ có trên nền tảng Apple.
// File này KHÔNG nằm trong Package.swift (chạy `swift test` trên Windows/Linux),
// còn Job.swift thì có. Target Xcode lấy cả thư mục nên vẫn có đủ cả hai.
extension JobState {
    /// Tên hiển thị, dịch được.
    var title: LocalizedStringResource {
        switch self {
        case .running: "Đang chạy"
        case .queued: "Đang chờ"
        case .succeeded: "Thành công"
        case .failed: "Lỗi"
        case .cancelled: "Đã huỷ"
        case .unknown: "Không rõ"
        }
    }
}
