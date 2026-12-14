import CIModels
import Foundation

// Tách khỏi Job.swift (module CIModels): `LocalizedStringResource` chỉ có trên nền tảng Apple, nên phần
// này nằm trong target app. Job.swift ở trong package nên vẫn chạy được `swift test` trên Windows/Linux.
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
