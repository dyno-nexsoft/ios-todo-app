import CIModels
import CINetworking
import Foundation

/// Máy chủ giả cho test của Bài 26: test tự viết thêm log, đổi trạng thái job, làm lỗi một lần đọc,
/// hay giữ lời gọi `log` lại cho tới khi test cho phép trả lời (để thử reentrancy).
///
/// Khác `DemoCIServer`: không chờ 120 ms mỗi lời gọi, không tự in log theo thời gian.
actor ScriptedCIAPI: CIAPI {
    private var logText: String
    private var jobState: JobState
    private var logFailuresLeft = 0
    private var holdsLogRequests = false
    private var heldRequests: [CheckedContinuation<Void, Never>] = []
    private var statusError: CIError?
    private var jobList: [Job] = []
    private var holdsJobsRequests = false
    private var heldJobsRequests: [CheckedContinuation<Void, Never>] = []
    /// Số lần `jobs` được gọi (Bài 32: đếm lần tự làm mới).
    private(set) var jobsCalls = 0
    /// Số lần `log` được gọi (kể cả lần lỗi, lần đang bị giữ).
    private(set) var logCalls = 0
    /// Số lần `log` đã trả lời xong (thành công hoặc lỗi).
    private(set) var finishedLogCalls = 0

    init(log: String = "", state: JobState = .running) {
        logText = log
        jobState = state
    }

    // MARK: - Test điều khiển

    func append(_ text: String) { logText += text }
    func setState(_ state: JobState) { jobState = state }
    /// `count` lần đọc log tới sẽ lỗi như mất mạng.
    func failNextLogReads(_ count: Int) { logFailuresLeft = count }
    func failStatus(with error: CIError) { statusError = error }
    /// Danh sách `jobs` trả về (trang duy nhất).
    func setJobs(_ jobs: [Job]) { jobList = jobs }
    /// Giữ mọi lời gọi `jobs` mới lại cho tới `releaseHeldJobsRequests` (Bài 32: sự kiện đến giữa lúc tải).
    func holdJobsRequests() { holdsJobsRequests = true }
    var heldJobsRequestCount: Int { heldJobsRequests.count }

    func releaseHeldJobsRequests() {
        holdsJobsRequests = false
        let held = heldJobsRequests
        heldJobsRequests = []
        held.forEach { $0.resume() }
    }

    /// Giữ mọi lời gọi `log` mới lại, KHÔNG phản ứng khi Task bị huỷ (giống một request đã gửi đi).
    func holdLogRequests() { holdsLogRequests = true }
    var heldRequestCount: Int { heldRequests.count }

    /// Cho mọi lời gọi `log` đang bị giữ trả lời, và thôi giữ.
    func releaseHeldRequests() {
        holdsLogRequests = false
        let held = heldRequests
        heldRequests = []
        held.forEach { $0.resume() }
    }

    // MARK: - CIAPI

    func log(id: String, offset: Int) async throws -> LogChunk {
        logCalls += 1
        defer { finishedLogCalls += 1 }
        if holdsLogRequests {
            await withCheckedContinuation { heldRequests.append($0) }
        }
        if logFailuresLeft > 0 {
            logFailuresLeft -= 1
            throw CIError.transport("mất mạng (giả)")
        }
        let bytes = Data(logText.utf8)
        let start = min(max(offset, 0), bytes.count)
        return LogChunk(data: bytes.subdata(in: start..<bytes.count), nextOffset: bytes.count)
    }

    func job(id: String) async throws -> Job {
        Job(id: id, state: jobState)
    }

    func health() async throws -> ServerHealth {
        ServerHealth(ok: true, appVersion: "test", uptimeSeconds: 1, hostname: "ci-test.local", services: [])
    }

    func status() async throws -> ServerStatus {
        if let statusError { throw statusError }
        return ServerStatus(running: [], queued: [])
    }

    func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage {
        jobsCalls += 1
        if holdsJobsRequests {
            await withCheckedContinuation { heldJobsRequests.append($0) }
        }
        return JobPage(jobs: jobList)
    }

    func cancel(id: String) async throws -> Job { throw CIError.transport("không dùng trong test") }
    func retry(id: String) async throws -> Job { throw CIError.transport("không dùng trong test") }
    func promote(id: String) async throws -> Job { throw CIError.transport("không dùng trong test") }
    func startBuild(_ parameters: [String: JSONValue]) async throws -> Job { throw CIError.transport("không dùng trong test") }
    func openAPISpec() async throws -> Data { throw CIError.transport("không dùng trong test") }
}
