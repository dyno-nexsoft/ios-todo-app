import CIShared
import Foundation

// Live Activity theo dõi một build (Bài 14). Cả app lẫn widget extension cùng `import CIModels`
// (xem project.yml): app tạo và cập nhật Live Activity, extension vẽ nó (giao diện ở module CIWidgetUI).
//
// File này là logic thuần (chỉ Foundation): chạy được `swift test` trên Windows.
// Phần gắn với ActivityKit (`ActivityAttributes`) nằm ở BuildActivity+ActivityKit.swift.

/// Trạng thái của job, rút gọn cho Live Activity.
///
/// Không dùng `JobState`: giữ dữ liệu Live Activity độc lập với dữ liệu của máy chủ (widget chỉ cần
/// trạng thái rút gọn), đổi qua lại nằm ở CIFeatures (BuildActivityWatcher.swift). Giá trị là chữ
/// (`rawValue`) để push từ máy chủ ghi được dễ dàng: `"phase": "running"`.
public enum BuildActivityPhase: String, Codable, Hashable, Sendable {
    case queued
    case running
    case succeeded
    case failed
    case cancelled
    /// Máy chủ trả trạng thái app chưa biết.
    case unknown

    /// Đã kết thúc (thành công, lỗi hoặc huỷ): kết thúc Live Activity.
    public var isFinished: Bool {
        switch self {
        case .succeeded, .failed, .cancelled: true
        case .queued, .running, .unknown: false
        }
    }
}

/// Dữ liệu của một Live Activity: phần KHÔNG đổi (job nào) và phần đổi theo thời gian (`ContentState`).
///
/// ActivityKit lưu cả hai dạng JSON (nên phải `Codable`), và mỗi bản cập nhật (`ContentState`, kể cả
/// gửi bằng push) không được quá 4 KB: chỉ chứa những gì màn hình khoá cần hiện, không chứa cả `Job`.
public struct BuildActivityAttributes: Codable, Hashable, Sendable {
    /// Phần thay đổi: app gửi bản mới bằng `activity.update(...)`, hoặc máy chủ gửi bằng push.
    public struct ContentState: Codable, Hashable, Sendable {
        public var phase: BuildActivityPhase
        /// Dòng log cuối (hoặc lý do lỗi), đã bỏ emoji ở đầu và cắt ngắn.
        public var lastLine: String?
        /// Lúc job bắt đầu chạy: màn hình khoá tự đếm thời gian chạy từ mốc này
        /// (`Text(timerInterval:)`), app không phải cập nhật mỗi giây.
        public var startedAt: Date?
        public var finishedAt: Date?

        public init(phase: BuildActivityPhase, lastLine: String? = nil, startedAt: Date? = nil, finishedAt: Date? = nil) {
            self.phase = phase
            self.lastLine = lastLine
            self.startedAt = startedAt
            self.finishedAt = finishedAt
        }
    }

    public let jobID: String
    public let runNumber: Int?
    /// Tên dễ đọc ("Build ứng dụng"), app dịch sẵn lúc bắt đầu, vì extension không biết
    /// cách đặt tên job của app.
    public let jobName: String

    public init(jobID: String, runNumber: Int?, jobName: String) {
        self.jobID = jobID
        self.runNumber = runNumber
        self.jobName = jobName
    }

    /// "#111". Job không có số lần chạy thì dùng id.
    public var label: String { runNumber.map { "#\($0)" } ?? jobID }

    /// "#111 · Build ứng dụng".
    public var title: String { "\(label) · \(jobName)" }

    /// Chạm vào Live Activity: mở chi tiết job (deep link của Bài 9).
    public var link: DeepLink { .job(id: jobID) }

    /// Mỗi bản cập nhật hết hạn sau 2 phút. Quá hạn mà app chưa gửi bản mới (app đã đóng),
    /// iOS đánh dấu "cũ" (`context.isStale`) và màn hình khoá nhắc mở app.
    public static let staleInterval: TimeInterval = 2 * 60

    /// Dòng log dài hơn thì cắt bớt: Live Activity chỉ hiện 1–2 dòng, và mỗi bản cập nhật tối đa 4 KB.
    package static let maxLineLength = 120
}

/// Live Activity còn ở lại màn hình khoá bao lâu sau khi job xong.
/// Ánh xạ sang `ActivityUIDismissalPolicy` của ActivityKit ở phía app.
public enum BuildActivityDismissal: Equatable, Sendable {
    /// Gỡ ngay.
    case immediate
    /// Để iOS quyết định: tối đa 4 giờ trên màn hình khoá, hoặc tới khi người dùng vuốt bỏ.
    case systemDefault
    /// Gỡ lúc `Date`.
    case after(Date)

    /// Job thành công còn hiện 15 phút: đủ để liếc thấy kết quả.
    static let successLinger: TimeInterval = 15 * 60

    /// - thành công: hiện thêm 15 phút rồi tự gỡ;
    /// - lỗi: để iOS giữ lâu nhất có thể, người dùng cần thấy và chạm vào để xem lỗi;
    /// - huỷ: thường do chính người dùng huỷ, không có gì để xem, gỡ ngay;
    /// - chưa xong (job biến mất, tắt công tắc): gỡ ngay, đừng để màn hình khoá hiện "Đang chạy" mãi.
    package static func forPhase(_ phase: BuildActivityPhase, now: Date) -> BuildActivityDismissal {
        switch phase {
        case .succeeded: .after(now.addingTimeInterval(successLinger))
        case .failed: .systemDefault
        case .cancelled, .queued, .running, .unknown: .immediate
        }
    }
}
