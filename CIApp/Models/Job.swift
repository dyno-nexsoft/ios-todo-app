import Foundation

/// Trạng thái của một job.
///
/// Không dùng `enum JobState: String` đơn thuần: nếu sau này máy chủ thêm trạng thái mới
/// (ví dụ "paused"), decode sẽ lỗi và cả danh sách không hiện được. Ở đây trạng thái lạ
/// được giữ lại trong `.unknown("paused")`, app vẫn chạy bình thường.
enum JobState: Codable, Hashable, Sendable {
    case running
    case queued
    case succeeded
    case failed
    case cancelled
    case unknown(String)

    init(rawValue: String) {
        switch rawValue {
        case "running": self = .running
        case "queued": self = .queued
        case "succeeded": self = .succeeded
        case "failed": self = .failed
        case "cancelled": self = .cancelled
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .running: "running"
        case .queued: "queued"
        case .succeeded: "succeeded"
        case .failed: "failed"
        case .cancelled: "cancelled"
        case .unknown(let value): value
        }
    }

    init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Đã kết thúc (thành công, lỗi hoặc huỷ): không cần theo dõi nữa.
    var isFinished: Bool {
        switch self {
        case .succeeded, .failed, .cancelled: true
        case .running, .queued, .unknown: false
        }
    }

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

/// Một job trên máy chủ CI (build, dọn dẹp, gen docs…).
///
/// Hầu hết thuộc tính là Optional: máy chủ có thể bỏ bớt trường (ví dụ `fields=summary`),
/// và app không được crash chỉ vì thiếu một trường phụ.
struct Job: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var state: JobState
    var command: String?
    var actionName: String?
    var actionParams: [String: JSONValue]?
    var createdBy: String?
    var promoted: Bool?
    var createdAt: Date?
    var startedAt: Date?
    var finishedAt: Date?
    var exitCode: Int?
    var lastLine: String?
    var runNumber: Int?
    var machine: String?
    var failure: String?
    var timedOut: Bool?
    var warnings: [String]?

    /// Tên trường trong JSON (snake_case) ↔ tên thuộc tính trong Swift (camelCase).
    ///
    /// Vì sao không dùng `decoder.keyDecodingStrategy = .convertFromSnakeCase` cho gọn?
    /// Chiến lược đó đổi tên MỌI khoá, kể cả khoá bên trong `action_params`
    /// ("error_id" thành "errorId"), nên app sẽ hiển thị sai tên tham số.
    enum CodingKeys: String, CodingKey {
        case id, state, command, promoted, machine, failure, warnings
        case actionName = "action_name"
        case actionParams = "action_params"
        case createdBy = "created_by"
        case createdAt = "created_at"
        case startedAt = "started_at"
        case finishedAt = "finished_at"
        case exitCode = "exit_code"
        case lastLine = "last_line"
        case runNumber = "run_number"
        case timedOut = "timed_out"
    }

    /// Tên ngắn để hiển thị, ví dụ "xcode.build".
    var title: String { actionName ?? id }

    /// Thời gian chạy: từ lúc bắt đầu tới lúc xong (hoặc tới `now` nếu đang chạy).
    func duration(now: Date = .now) -> TimeInterval? {
        guard let startedAt else { return nil }
        return (finishedAt ?? now).timeIntervalSince(startedAt)
    }
}

/// Một trang danh sách job. Còn trang cũ hơn thì có `nextCursor`.
struct JobPage: Codable, Sendable, Equatable {
    var jobs: [Job]
    var nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case jobs
        case nextCursor = "next_cursor"
    }
}

/// Một đoạn log đọc từ `offset`. Gọi lại với `nextOffset` để đọc phần tiếp theo.
struct LogChunk: Sendable, Equatable {
    var data: Data
    var nextOffset: Int
}
