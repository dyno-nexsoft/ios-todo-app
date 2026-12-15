import CIModels
import CINetworking
import Foundation

/// Máy chủ giả CÓ luồng SSE cho test của Bài 32. Mỗi lần app mở luồng là một "kết nối" test tự điều khiển:
/// gửi sự kiện, làm rớt (ném lỗi), đóng. Các lời gọi thường (`log`, `jobs`…) chuyển cho `ScriptedCIAPI`.
///
/// Không phải `actor`: `jobEvents`/`statusEvents` không `async` (giống protocol), phải ghi lại kết nối ngay
/// khi được gọi. Trạng thái được bảo vệ bằng `NSLock` như `ManualClock`, nên `@unchecked Sendable`.
final class StreamingCIAPI: CIAPI, @unchecked Sendable {
    /// Một lần mở luồng. `send`, `drop`, `close` điều khiển nó từ test.
    final class Connection<Event: Sendable>: @unchecked Sendable {
        let lastEventID: String?
        private let continuation: AsyncThrowingStream<Event, any Error>.Continuation
        private let lock = NSLock()
        private var closed = false

        init(lastEventID: String?, continuation: AsyncThrowingStream<Event, any Error>.Continuation) {
            self.lastEventID = lastEventID
            self.continuation = continuation
        }

        /// App đã ngừng nghe (Task bị huỷ) hoặc luồng đã kết thúc.
        var isClosed: Bool { lock.withLock { closed } }
        func markClosed() { lock.withLock { closed = true } }

        func send(_ event: Event) { continuation.yield(event) }
        /// Rớt kết nối giữa chừng.
        func drop(_ error: CIError = .transport("mất mạng (giả)")) { continuation.finish(throwing: error) }
        /// Máy chủ đóng luồng bình thường.
        func close() { continuation.finish() }
    }

    let base: ScriptedCIAPI
    private let lock = NSLock()
    private var jobConnections: [Connection<JobStreamEvent>] = []
    private var statusConnections: [Connection<StatusStreamEvent>] = []
    /// Lỗi trả ngay cho các lần mở luồng tới (như máy chủ cũ trả 404), lần lượt.
    private var openErrors: [CIError] = []

    init(base: ScriptedCIAPI = ScriptedCIAPI()) {
        self.base = base
    }

    // MARK: - Test điều khiển

    /// `count` lần mở luồng tới (job hoặc trạng thái) hỏng ngay với `error`.
    func failNextOpens(_ count: Int, with error: CIError) {
        lock.withLock { openErrors += Array(repeating: error, count: count) }
    }

    var jobConnectionCount: Int { lock.withLock { jobConnections.count } }
    var statusConnectionCount: Int { lock.withLock { statusConnections.count } }
    func jobConnection(_ index: Int) -> Connection<JobStreamEvent> { lock.withLock { jobConnections[index] } }
    func statusConnection(_ index: Int) -> Connection<StatusStreamEvent> { lock.withLock { statusConnections[index] } }

    // MARK: - Luồng

    func jobEvents(id: String, lastEventID: String?) -> AsyncThrowingStream<JobStreamEvent, any Error> {
        open(lastEventID: lastEventID) { connection in jobConnections.append(connection) }
    }

    func statusEvents() -> AsyncThrowingStream<StatusStreamEvent, any Error> {
        open(lastEventID: nil) { connection in statusConnections.append(connection) }
    }

    private func open<Event: Sendable>(
        lastEventID: String?,
        record: (Connection<Event>) -> Void
    ) -> AsyncThrowingStream<Event, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Event.self)
        let connection = Connection(lastEventID: lastEventID, continuation: continuation)
        continuation.onTermination = { _ in connection.markClosed() }
        let error: CIError? = lock.withLock {
            record(connection)
            return openErrors.isEmpty ? nil : openErrors.removeFirst()
        }
        if let error { continuation.finish(throwing: error) }
        return stream
    }

    // MARK: - Lời gọi thường: chuyển cho ScriptedCIAPI

    func health() async throws -> ServerHealth { try await base.health() }
    func status() async throws -> ServerStatus { try await base.status() }
    func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage {
        try await base.jobs(state: state, before: cursor, limit: limit)
    }

    func job(id: String) async throws -> Job { try await base.job(id: id) }
    func log(id: String, offset: Int) async throws -> LogChunk { try await base.log(id: id, offset: offset) }
    func cancel(id: String) async throws -> Job { try await base.cancel(id: id) }
    func retry(id: String) async throws -> Job { try await base.retry(id: id) }
    func promote(id: String) async throws -> Job { try await base.promote(id: id) }
    func startBuild(_ parameters: [String: JSONValue]) async throws -> Job { try await base.startBuild(parameters) }
    func openAPISpec() async throws -> Data { try await base.openAPISpec() }
}
