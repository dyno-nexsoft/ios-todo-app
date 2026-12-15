import Foundation

// Bài 32: các sự kiện máy chủ đẩy về qua SSE, đã đọc thành kiểu Swift.
// `SSEParser` (ServerSentEvents.swift) cho ra `SSEFrame` (chữ); file này đọc chữ JSON trong `data:`.

/// Một sự kiện của luồng job: `GET /jobs/{id}/events?raw=1`.
public struct JobStreamEvent: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Đang xếp hàng, ở vị trí này (đếm từ 1).
        case queued(position: Int?)
        /// Bắt đầu chạy. `immediate`: được cho chạy ngay cạnh hàng đợi.
        case started(immediate: Bool)
        case promoted
        /// Một dòng trạng thái ngắn (giống `Job.lastLine`).
        case status(line: String)
        /// Một đoạn log (chỉ có khi mở luồng với `raw=1`).
        case log(chunk: String)
        /// Có trục trặc; job có thể vẫn chạy tiếp.
        case error(message: String)
        /// Job đã xong. Sau sự kiện này máy chủ đóng luồng.
        case finished(state: JobState, exitCode: Int?)
        /// Loại sự kiện app chưa biết (máy chủ mới hơn app). Giữ lại, không làm hỏng luồng,
        /// giống `JobState.unknown`.
        case unknown(String)
    }

    public var kind: Kind
    /// Mã `id:` của frame: `<seq>` hoặc `<seq>/<offset>` (khi `raw=1`). Rớt mạng thì gửi lại trong
    /// header `Last-Event-ID` để máy chủ phát tiếp đúng chỗ.
    public var id: String?
    /// Số thứ tự sự kiện (từ 1, tăng 1). Sự kiện `log` không có `seq` riêng: lấy từ `id`.
    public var seq: Int?
    /// Vị trí byte của log NGAY SAU sự kiện này (phần `<offset>` của `id`). Với sự kiện `log`: đoạn log
    /// này kết thúc ở byte `logOffset`, tức bắt đầu ở `logOffset - số byte của đoạn`.
    public var logOffset: Int?

    public init(kind: Kind, id: String? = nil, seq: Int? = nil, logOffset: Int? = nil) {
        self.kind = kind
        self.id = id
        self.seq = seq
        self.logOffset = logOffset
    }

    /// Đọc một frame của luồng job. Loại lạ → `.unknown`; loại đã biết mà JSON hỏng → ném lỗi.
    public init(frame: SSEFrame) throws {
        let ids = Self.parseID(frame.id)
        id = frame.id
        seq = ids.seq
        logOffset = ids.offset
        let data = Data(frame.data.utf8)
        let decoder = JSONDecoder()
        switch frame.event {
        case "queued":
            kind = try .queued(position: decoder.decode(Payload.Queued.self, from: data).position)
        case "started":
            kind = try .started(immediate: decoder.decode(Payload.Started.self, from: data).immediate ?? false)
        case "promoted":
            kind = .promoted
        case "status":
            kind = try .status(line: decoder.decode(Payload.Status.self, from: data).line)
        case "log":
            let payload = try decoder.decode(Payload.Log.self, from: data)
            kind = .log(chunk: payload.chunk)
            // Không có `id:` dạng `<seq>/<offset>`: dùng `offset` trong data (cùng giá trị, xem ví dụ ở tài liệu)
            logOffset = logOffset ?? payload.offset
        case "error":
            kind = try .error(message: decoder.decode(Payload.Failure.self, from: data).message)
        case "finished":
            let payload = try decoder.decode(Payload.Finished.self, from: data)
            kind = .finished(state: JobState(rawValue: payload.state), exitCode: payload.exitCode)
        default:
            kind = .unknown(frame.event)
        }
        // Sự kiện có `seq` trong data (mọi loại trừ `log`): tin data hơn phần đầu của `id`
        if let seqInData = try? decoder.decode(Payload.Sequenced.self, from: data).seq {
            seq = seqInData
        }
    }

    /// `"7"` → (7, nil); `"7/2048"` → (7, 2048); `nil` hay chữ lạ → (nil, nil).
    package static func parseID(_ id: String?) -> (seq: Int?, offset: Int?) {
        guard let id else { return (nil, nil) }
        let parts = id.split(separator: "/", omittingEmptySubsequences: false)
        let seq = parts.first.flatMap { Int($0) }
        let offset = parts.count > 1 ? Int(parts[1]) : nil
        return (seq, offset)
    }
}

/// Hình dạng JSON của từng loại sự kiện luồng job (snake_case như máy chủ trả).
private enum Payload {
    struct Sequenced: Decodable { let seq: Int? }
    struct Queued: Decodable { let position: Int? }
    struct Started: Decodable { let immediate: Bool? }
    struct Status: Decodable { let line: String }
    struct Log: Decodable {
        let chunk: String
        let offset: Int?
    }

    struct Failure: Decodable { let message: String }
    struct Finished: Decodable {
        let state: String
        let exitCode: Int?

        enum CodingKeys: String, CodingKey {
            case state
            case exitCode = "exit_code"
        }
    }
}

/// Một sự kiện của luồng trạng thái máy chủ: `GET /status/events`.
///
/// Luồng này KHÔNG phát lại (mọi `id` là `0`): rớt mạng thì nối lại rồi tải lại danh sách.
public enum StatusStreamEvent: Sendable, Equatable {
    /// Đã mở được luồng (máy chủ trả `200 text/event-stream`). Máy chủ KHÔNG gửi sự kiện này: client tự
    /// thêm vào đầu luồng, giống `onopen` của `EventSource` trong trình duyệt. Nhờ nó app biết luồng đang
    /// chạy dù chưa có job nào đổi, và biết lúc nối lại xong để tải lại danh sách.
    case connected
    /// Một job mới hoặc vừa đổi (bản tóm tắt, như trong danh sách job).
    case jobUpsert(Job)
    case jobRemoved(id: String)
    /// Trạng thái máy chủ mới (giống `GET /status`).
    case status(ServerStatus)
    /// Sự kiện app không dùng (`notifications`, `changed`) hoặc chưa biết.
    case ignored(String)

    /// Đọc một frame của luồng trạng thái. Loại lạ → `.ignored`; loại đã biết mà JSON hỏng → ném lỗi.
    public init(frame: SSEFrame) throws {
        let data = Data(frame.data.utf8)
        let decoder = CIDate.makeDecoder()
        switch frame.event {
        case "job_upsert":
            self = try .jobUpsert(decoder.decode(Job.self, from: data))
        case "job_removed":
            struct Removed: Decodable { let id: String }
            self = try .jobRemoved(id: decoder.decode(Removed.self, from: data).id)
        case "status":
            self = try .status(decoder.decode(ServerStatus.self, from: data))
        default:
            self = .ignored(frame.event)
        }
    }
}
