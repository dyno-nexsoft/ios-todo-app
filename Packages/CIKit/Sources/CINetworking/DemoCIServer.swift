import CIModels
import CIShared
import Foundation

/// Máy chủ CI GIẢ LẬP, chạy ngay trong app.
///
/// Dùng cho: nút "Dùng thử với dữ liệu mẫu", UI test và ảnh chụp trên GitHub Actions
/// (máy macOS của GitHub không vào được mạng nội bộ của bạn), và Xcode Preview.
///
/// `actor`: nhiều màn hình cùng gọi (danh sách tự làm mới, log đang chạy…), actor đảm bảo
/// mỗi lúc chỉ một lời gọi được đọc/ghi dữ liệu bên trong, không bị tranh chấp (data race).
///
/// Dữ liệu mẫu là CI kiểu Xcode Cloud cho một app giả tên "Notes" chạy trên mọi nền tảng của Apple
/// (iPhone, iPad, Mac, Apple Watch, Apple TV, Apple Vision Pro). Không chứa thông tin của máy chủ thật.
public actor DemoCIServer: CIAPI {
    /// Máy chủ giả lập dùng chung trong app. UI test thông báo mở app với `LaunchArgument.fastDemoJobs`
    /// để job mới chạy xong sau vài giây; UI test offline mở với `LaunchArgument.offline` để giả lập mất mạng.
    public static let shared = DemoCIServer(
        jobDuration: ProcessInfo.processInfo.arguments.contains(LaunchArgument.fastDemoJobs) ? 3 : 40,
        isOffline: ProcessInfo.processInfo.arguments.contains(LaunchArgument.uiTesting)
            && ProcessInfo.processInfo.arguments.contains(LaunchArgument.offline)
    )

    private var jobs: [Job]
    private var logs: [String: String]
    /// Job tạo trong phiên demo (build mới, chạy lại): trạng thái tự đổi theo thời gian.
    private var simulated: Set<String> = []
    private var nextRun = 110
    private let bootedAt: Date
    /// Job mới tạo: chờ `queueDelay` giây rồi chạy `jobDuration` giây.
    private let queueDelay: TimeInterval
    private let jobDuration: TimeInterval
    /// Giả lập mất mạng: mọi yêu cầu đều ném lỗi giống `HTTPCIClient` khi không có mạng.
    private let isOffline: Bool

    public init(now: Date = .now, queueDelay: TimeInterval = 4, jobDuration: TimeInterval = 40, isOffline: Bool = false) {
        bootedAt = now
        self.queueDelay = queueDelay
        self.jobDuration = jobDuration
        self.isOffline = isOffline
        jobs = Self.sampleJobs(now: now)
        logs = Self.sampleLogs()
    }

    // MARK: - CIAPI

    public func health() async throws -> ServerHealth {
        try await latency()
        return ServerHealth(
            ok: true,
            appVersion: "demo",
            uptimeSeconds: 93_784,
            hostname: "ci-demo.local",
            services: [
                .init(id: "git", name: "Git", state: "up"),
                .init(id: "signing", name: "Code signing", state: "up"),
                .init(id: "app-store-connect", name: "App Store Connect", state: "up"),
                .init(id: "notifications", name: "Notifications", state: "down"),
            ]
        )
    }

    public func status() async throws -> ServerStatus {
        try await latency()
        return Self.status(of: currentJobs())
    }

    public func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage {
        try await latency()
        var list = currentJobs()
        if let state { list = list.filter { $0.state == state } }
        if let cursor, let index = list.firstIndex(where: { $0.id == cursor }) {
            list = Array(list[(index + 1)...])
        }
        let page = Array(list.prefix(limit))
        let hasMore = list.count > page.count
        return JobPage(jobs: page, nextCursor: hasMore ? page.last?.id : nil)
    }

    public func job(id: String) async throws -> Job {
        try await latency()
        guard let job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        return job
    }

    public func log(id: String, offset: Int) async throws -> LogChunk {
        try await latency()
        guard let job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        // Job đang chạy: mỗi lần đọc hết log thì "in" thêm một dòng, giống log thật đang chạy.
        if job.state == .running, offset >= (logs[id] ?? "").utf8.count {
            printNextLine(of: id)
        }
        let bytes = Data((logs[id] ?? "").utf8)
        let start = min(max(offset, 0), bytes.count)
        return LogChunk(data: bytes.subdata(in: start..<bytes.count), nextOffset: bytes.count)
    }

    public func cancel(id: String) async throws -> Job {
        try await latency()
        guard var job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        guard !job.state.isFinished else {
            throw CIError.server(status: 409, code: "job.finished", message: "Job `\(id)` has already finished.")
        }
        job.state = .cancelled
        job.finishedAt = .now
        job.lastLine = "⏹ Cancelled"
        simulated.remove(id)
        replace(job)
        return job
    }

    public func retry(id: String) async throws -> Job {
        try await latency()
        guard let original = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        return enqueue(action: original.actionName ?? "xcode.build", params: original.actionParams ?? [:])
    }

    public func promote(id: String) async throws -> Job {
        try await latency()
        guard var job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        guard job.state == .queued else {
            throw CIError.server(status: 409, code: "job.not_queued", message: "Job `\(id)` is not queued.")
        }
        job.promoted = true
        job.state = .running
        job.startedAt = .now
        job.machine = "runner-2"
        job.lastLine = "▶ Started"
        replace(job)
        return job
    }

    public func startBuild(_ parameters: [String: JSONValue]) async throws -> Job {
        try await latency()
        guard parameters["branch"]?.stringValue?.isEmpty == false else {
            throw CIError.server(status: 400, code: "params.invalid", message: "`branch` is required.")
        }
        var params = parameters
        params["platform"] = params["platform"] ?? .string("All platforms")
        params["configuration"] = params["configuration"] ?? .string("Release")
        return enqueue(action: "xcode.build", params: params)
    }

    public func openAPISpec() async throws -> Data {
        try await latency()
        return Data(Self.openAPI.utf8)
    }

    // MARK: - Mô phỏng

    /// Job đang chạy: "in" thêm dòng kế tiếp của kịch bản build. Hết kịch bản thì thôi.
    private func printNextLine(of id: String) {
        let text = logs[id] ?? ""
        let printed = text.split(separator: "\n").count
        guard printed < Self.buildScript.count else { return }
        logs[id] = text + Self.buildScript[printed] + "\n"
    }

    /// Chậm một chút như mạng thật, để thấy được trạng thái "đang tải".
    private func latency() async throws {
        try await Task.sleep(for: .milliseconds(120))
        if isOffline {
            // Cùng dạng lỗi `HTTPCIClient` ném khi URLSession báo mất mạng
            throw CIError.transport(URLError(.notConnectedToInternet).localizedDescription)
        }
    }

    private func notFound(_ id: String) -> CIError {
        .server(status: 404, code: "job.unknown", message: "Job `\(id)` not found.")
    }

    private func enqueue(action: String, params: [String: JSONValue]) -> Job {
        nextRun += 1
        let job = Job(
            id: "j-demo-\(nextRun)",
            state: .queued,
            command: "ci_scripts/\(action.split(separator: ".").last ?? "build").sh",
            actionName: action,
            actionParams: params,
            createdBy: "demo",
            promoted: false,
            createdAt: .now,
            runNumber: nextRun
        )
        jobs.insert(job, at: 0)
        simulated.insert(job.id)
        logs[job.id] = ""
        return job
    }

    private func replace(_ job: Job) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            jobs[index] = job
        }
    }

    /// Job tạo trong phiên demo: chờ `queueDelay` (4 giây) → chạy `jobDuration` (40 giây) → thành công.
    private func currentJobs(now: Date = .now) -> [Job] {
        for id in simulated {
            guard let index = jobs.firstIndex(where: { $0.id == id }),
                  let createdAt = jobs[index].createdAt
            else { continue }
            var job = jobs[index]
            let startAt = job.startedAt ?? createdAt.addingTimeInterval(queueDelay)
            let finishAt = startAt.addingTimeInterval(jobDuration)
            if now >= finishAt {
                job.state = .succeeded
                job.startedAt = startAt
                job.finishedAt = finishAt
                job.exitCode = 0
                job.machine = job.machine ?? "runner-1"
                job.lastLine = "✅ Succeeded"
                logs[id] = Self.buildScript.joined(separator: "\n") + "\n"
                simulated.remove(id)
            } else if now >= startAt {
                job.state = .running
                job.startedAt = startAt
                job.machine = job.machine ?? "runner-1"
                job.lastLine = job.lastLine ?? "▶ Started"
            }
            jobs[index] = job
        }
        return jobs
    }
}

// MARK: - Luồng sự kiện giả lập (Bài 32)

extension DemoCIServer {
    /// Luồng của một job, giống `GET /jobs/{id}/events?raw=1`: `started`, log mới mỗi 2 giây (job đang
    /// chạy "in" thêm một dòng), `finished` khi job xong. Nối lại với `lastEventID` (`<seq>/<offset>`)
    /// thì phát tiếp từ đúng byte đó, như máy chủ thật.
    ///
    /// `nonisolated`: hàm của protocol không `async`, nên không chạy trong actor được. Nó chỉ dựng stream;
    /// việc phát chạy trong một Task gọi vào actor (`streamJob`).
    public nonisolated func jobEvents(id: String, lastEventID: String?) -> AsyncThrowingStream<JobStreamEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: JobStreamEvent.self)
        let task = Task {
            do {
                try await self.streamJob(id: id, lastEventID: lastEventID, to: continuation)
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Luồng trạng thái, giống `GET /status/events`: mỗi giây so danh sách job với lần trước, job mới
    /// hoặc đổi thì phát `job_upsert`, hàng đợi đổi thì phát `status`.
    public nonisolated func statusEvents() -> AsyncThrowingStream<StatusStreamEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: StatusStreamEvent.self)
        let task = Task {
            do {
                try await self.streamStatus(to: continuation)
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    private func streamJob(
        id: String,
        lastEventID: String?,
        to continuation: AsyncThrowingStream<JobStreamEvent, any Error>.Continuation
    ) async throws {
        try await latency()
        let resume = JobStreamEvent.parseID(lastEventID)
        var seq = resume.seq ?? 0
        var sentBytes = resume.offset ?? 0   // số byte log đã gửi
        if resume.seq == nil {
            guard currentJobs().contains(where: { $0.id == id }) else { throw notFound(id) }
            seq += 1
            continuation.yield(JobStreamEvent(kind: .started(immediate: false), id: "\(seq)/\(sentBytes)",
                                              seq: seq, logOffset: sentBytes))
        }
        while true {
            guard let job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
            let bytes = Data((logs[id] ?? "").utf8)
            if bytes.count > sentBytes {
                let chunk = String(decoding: bytes.subdata(in: sentBytes..<bytes.count), as: UTF8.self)
                sentBytes = bytes.count
                // Như máy chủ thật: sự kiện `log` không có `seq` riêng, `id` mang seq gần nhất và vị trí byte
                continuation.yield(JobStreamEvent(kind: .log(chunk: chunk), id: "\(seq)/\(sentBytes)",
                                                  seq: seq, logOffset: sentBytes))
            }
            if job.state.isFinished {
                seq += 1
                continuation.yield(JobStreamEvent(kind: .finished(state: job.state, exitCode: job.exitCode),
                                                  id: "\(seq)/\(sentBytes)", seq: seq, logOffset: sentBytes))
                return   // máy chủ đóng luồng sau `finished`
            }
            try await Task.sleep(for: AppConfig.Refresh.log)
            if job.state == .running { printNextLine(of: id) }
        }
    }

    private func streamStatus(to continuation: AsyncThrowingStream<StatusStreamEvent, any Error>.Continuation) async throws {
        try await latency()
        continuation.yield(.connected)
        var known = currentJobs()
        var lastStatus = Self.status(of: known)
        while true {
            try await Task.sleep(for: .seconds(1))
            let now = currentJobs()
            let before = Dictionary(known.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            // Cũ trước, mới sau: job mới nhất được thêm lên đầu danh sách cuối cùng
            for job in now.reversed() where before[job.id] != job {
                continuation.yield(.jobUpsert(job))
            }
            let ids = Set(now.map(\.id))
            for job in known where !ids.contains(job.id) {
                continuation.yield(.jobRemoved(id: job.id))
            }
            known = now
            let status = Self.status(of: now)
            if status != lastStatus {
                continuation.yield(.status(status))
                lastStatus = status
            }
        }
    }

    private static func status(of jobs: [Job]) -> ServerStatus {
        ServerStatus(running: jobs.filter { $0.state == .running }, queued: jobs.filter { $0.state == .queued })
    }
}
