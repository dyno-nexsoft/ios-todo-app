import Foundation

/// Trạng thái của một job.
///
/// Không dùng `enum JobState: String` đơn thuần: nếu sau này máy chủ thêm trạng thái mới
/// (ví dụ "paused"), decode sẽ lỗi và cả danh sách không hiện được. Ở đây trạng thái lạ
/// được giữ lại trong `.unknown("paused")`, app vẫn chạy bình thường.
public enum JobState: Codable, Hashable, Sendable {
    case running
    case queued
    case succeeded
    case failed
    case cancelled
    case unknown(String)

    public init(rawValue: String) {
        switch rawValue {
        case "running": self = .running
        case "queued": self = .queued
        case "succeeded": self = .succeeded
        case "failed": self = .failed
        case "cancelled": self = .cancelled
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: String {
        switch self {
        case .running: "running"
        case .queued: "queued"
        case .succeeded: "succeeded"
        case .failed: "failed"
        case .cancelled: "cancelled"
        case .unknown(let value): value
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(rawValue: decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Đã kết thúc (thành công, lỗi hoặc huỷ): không cần theo dõi nữa.
    public var isFinished: Bool {
        switch self {
        case .succeeded, .failed, .cancelled: true
        case .running, .queued, .unknown: false
        }
    }

    // Tên hiển thị (`title`) nằm ở JobState+Title.swift trong target app: `LocalizedStringResource` chỉ
    // có trên nền tảng Apple, tách ra để file này biên dịch được cả trên Windows/Linux.
}

/// Một job trên máy chủ CI (build, dọn dẹp, gen docs…).
///
/// Hầu hết thuộc tính là Optional: máy chủ có thể bỏ bớt trường (ví dụ `fields=summary`),
/// và app không được crash chỉ vì thiếu một trường phụ.
public struct Job: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public var state: JobState
    public var command: String?
    public var actionName: String?
    package var actionParams: [String: JSONValue]?
    public var createdBy: String?
    public var promoted: Bool?
    public var createdAt: Date?
    public var startedAt: Date?
    public var finishedAt: Date?
    public var exitCode: Int?
    public var lastLine: String?
    public var runNumber: Int?
    public var machine: String?
    public var failure: String?
    public var timedOut: Bool?
    var warnings: [String]?

    public init(
        id: String,
        state: JobState,
        command: String? = nil,
        actionName: String? = nil,
        actionParams: [String: JSONValue]? = nil,
        createdBy: String? = nil,
        promoted: Bool? = nil,
        createdAt: Date? = nil,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        exitCode: Int? = nil,
        lastLine: String? = nil,
        runNumber: Int? = nil,
        machine: String? = nil,
        failure: String? = nil,
        timedOut: Bool? = nil,
        warnings: [String]? = nil
    ) {
        self.id = id
        self.state = state
        self.command = command
        self.actionName = actionName
        self.actionParams = actionParams
        self.createdBy = createdBy
        self.promoted = promoted
        self.createdAt = createdAt
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.exitCode = exitCode
        self.lastLine = lastLine
        self.runNumber = runNumber
        self.machine = machine
        self.failure = failure
        self.timedOut = timedOut
        self.warnings = warnings
    }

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
    public var title: String { actionName ?? id }

    /// Thời gian chạy: từ lúc bắt đầu tới lúc xong (hoặc tới `now` nếu đang chạy).
    public func duration(now: Date = .now) -> TimeInterval? {
        guard let startedAt else { return nil }
        return (finishedAt ?? now).timeIntervalSince(startedAt)
    }
}

/// Một trang danh sách job. Còn trang cũ hơn thì có `nextCursor`.
public struct JobPage: Codable, Sendable, Equatable {
    public var jobs: [Job]
    package var nextCursor: String?

    public init(jobs: [Job], nextCursor: String? = nil) {
        self.jobs = jobs
        self.nextCursor = nextCursor
    }

    enum CodingKeys: String, CodingKey {
        case jobs
        case nextCursor = "next_cursor"
    }
}

/// Một đoạn log đọc từ `offset`. Gọi lại với `nextOffset` để đọc phần tiếp theo.
public struct LogChunk: Sendable, Equatable {
    public var data: Data
    package var nextOffset: Int

    public init(data: Data, nextOffset: Int) {
        self.data = data
        self.nextOffset = nextOffset
    }
}
