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
        let all = currentJobs()
        return ServerStatus(
            running: all.filter { $0.state == .running },
            queued: all.filter { $0.state == .queued }
        )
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
        var text = logs[id] ?? ""

        // Job đang chạy: mỗi lần đọc hết log thì "in" thêm một dòng, giống log thật đang chạy.
        if job.state == .running, offset >= text.utf8.count {
            let script = Self.buildScript
            let printed = text.split(separator: "\n").count
            if printed < script.count {
                text += script[printed] + "\n"
                logs[id] = text
            }
        }
        let bytes = Data(text.utf8)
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

// MARK: - Dữ liệu mẫu

extension DemoCIServer {
    // swiftlint:disable:next function_body_length
    public static func sampleJobs(now: Date) -> [Job] {   // dài vì toàn là dữ liệu mẫu
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        func params(_ branch: String, _ platform: String, _ configuration: String = "Debug") -> [String: JSONValue] {
            ["branch": .string(branch), "platform": .string(platform), "configuration": .string(configuration)]
        }
        let release = params("main", "All platforms", "Release")

        var list: [Job] = [
            Job(id: "j-demo-109", state: .queued, command: "ci_scripts/test.sh",
                actionName: "xcode.test", actionParams: params("feature/search", "iPad"),
                createdBy: "alex", promoted: false, createdAt: ago(1), runNumber: 109),
            Job(id: "j-demo-108", state: .running, command: "ci_scripts/build.sh",
                actionName: "xcode.build", actionParams: release, createdBy: "sam", promoted: false,
                createdAt: ago(4), startedAt: ago(3.8), lastLine: "▶ Building for Apple Watch",
                runNumber: 108, machine: "runner-1"),
            Job(id: "j-demo-107", state: .failed, command: "ci_scripts/test.sh",
                actionName: "xcode.test", actionParams: params("feature/sync", "iPhone"),
                createdBy: "taylor", promoted: false,
                createdAt: ago(26), startedAt: ago(25.5), finishedAt: ago(20), exitCode: 65,
                lastLine: "❌ Failed (exit 65)", runNumber: 107, machine: "runner-2",
                failure: "🧪 2 tests failed on the iPhone simulator. Fix them on the branch, push, then run the job again.",
                timedOut: false),
            Job(id: "j-demo-106", state: .succeeded, command: "ci_scripts/archive.sh",
                actionName: "xcode.archive", actionParams: release, createdBy: "sam", promoted: false,
                createdAt: ago(75), startedAt: ago(74), finishedAt: ago(62), exitCode: 0,
                lastLine: "✅ Succeeded", runNumber: 106, machine: "runner-1"),
            Job(id: "j-demo-105", state: .succeeded, command: "ci_scripts/analyze.sh",
                actionName: "xcode.analyze", actionParams: params("main", "Mac"), createdBy: "CI Bot",
                promoted: false, createdAt: ago(130), startedAt: ago(130), finishedAt: ago(129.3),
                exitCode: 0, lastLine: "✅ Succeeded", runNumber: 105, machine: "runner-2"),
            Job(id: "j-demo-104", state: .cancelled, command: "ci_scripts/build.sh",
                actionName: "xcode.build", actionParams: params("feature/widgets", "Apple Vision Pro"),
                createdBy: "alex", promoted: false,
                createdAt: ago(190), startedAt: ago(189), finishedAt: ago(186),
                lastLine: "⏹ Cancelled", runNumber: 104, machine: "runner-1"),
            Job(id: "j-demo-103", state: .succeeded, command: "ci_scripts/clean.sh",
                actionName: "runner.clean", actionParams: [:], createdBy: "CI Bot",
                promoted: false, createdAt: ago(300), startedAt: ago(300), finishedAt: ago(299.9),
                exitCode: 0, lastLine: "✅ Succeeded", runNumber: 103, machine: "runner-2"),
            Job(id: "j-demo-102", state: .failed, command: "ci_scripts/testflight.sh",
                actionName: "xcode.testflight", actionParams: ["build": .string("j-demo-099")],
                createdBy: "taylor", promoted: false,
                createdAt: ago(1_440), startedAt: ago(1_440), finishedAt: ago(1_438), exitCode: 1,
                lastLine: "❌ Failed (exit 1)", runNumber: 102, machine: "runner-1",
                failure: "📦 App Store Connect answered 503. Try again in a few minutes."),
        ]

        // Thêm job cũ để thử cuộn tải thêm trang (mỗi trang 30 job), trải đều 6 ngày trước.
        // Thời gian chạy khác nhau (7–14 phút) và thỉnh thoảng có test lỗi, để biểu đồ thống kê
        // (Bài 16) có nội dung. Tổng số job vẫn là 48 (ViewModelTests đếm).
        for offset in 0..<40 {
            let number = 101 - offset
            let start = ago(Double(1_500 + offset * 180))
            let isTest = offset.isMultiple(of: 3)
            let failed = isTest && offset % 6 == 3   // job 98, 92, 86, 80, 74, 68, 62
            let duration = TimeInterval(420 + offset * 37 % 11 * 45)
            list.append(Job(
                id: "j-demo-\(number)", state: failed ? .failed : .succeeded,
                command: isTest ? "ci_scripts/test.sh" : "ci_scripts/build.sh",
                actionName: isTest ? "xcode.test" : "xcode.build",
                actionParams: isTest ? params("main", "iPhone") : release,
                createdBy: isTest ? "CI Bot" : "sam", promoted: false,
                createdAt: start, startedAt: start, finishedAt: start.addingTimeInterval(duration),
                exitCode: failed ? 65 : 0, lastLine: failed ? "❌ Failed (exit 65)" : "✅ Succeeded",
                runNumber: number, machine: "runner-1",
                failure: failed ? "🧪 1 test failed on the iPhone simulator. Fix it on the branch, push, then run the job again." : nil
            ))
        }
        return list
    }

    /// Các dòng log của một lần build thành công cho mọi nền tảng.
    /// Có cả mã màu ANSI (xem `LogText.stripANSI`).
    static let buildScript: [String] = [
        "▶ Job started on runner-1",
        "$ git fetch origin main",
        "✔ Notes @ 3f2a9c1 (main)",
        "▶ Resolving Swift packages",
        "Resolved 6 packages (3.1s)",
        "▶ Analyzing",
        "\u{1B}[32m✔ No issues found (84 files)\u{1B}[0m",
        "▶ Running tests on the iPhone simulator",
        "Executed 214 tests, with 0 failures (12.8s)",
        "▶ Building for iPhone",
        "▶ Building for iPad",
        "▶ Building for Mac",
        "▶ Building for Apple Watch",
        "▶ Building for Apple TV",
        "▶ Building for Apple Vision Pro",
        "▶ Archiving (xcodebuild archive)",
        "Archive succeeded.                           184.2s",
        "✔ Exported Notes.ipa (24.6 MB) and Notes.pkg (31.2 MB)",
        "▶ Uploading to TestFlight",
        "✔ Notes 2.1 (108) uploaded, processing on App Store Connect",
        "✅ Succeeded",
    ]

    static func sampleLogs() -> [String: String] {
        let success = buildScript.joined(separator: "\n") + "\n"
        // Định dạng gọn kiểu xcbeautify: mỗi dòng ngắn, đọc được trên màn hình iPhone
        let failed = (Array(buildScript.prefix(8)) + [
            "Test Suite 'SyncServiceTests' started",
            "  ✖ testMergeKeepsNewest, XCTAssertEqual failed: (\"2\") is not equal to (\"3\")",
            "    SyncServiceTests.swift:42",
            "Test Suite 'NoteStoreTests' started",
            "  ✖ testDeleteRemovesAttachments, XCTAssertTrue failed",
            "    NoteStoreTests.swift:88",
            "Executed 214 tests, with 2 failures (12.4s)",
            "🧪 2 tests failed on the iPhone simulator. Fix them on the branch, push, then run the job again.",
            "❌ Failed (exit 65)",
        ]).joined(separator: "\n") + "\n"

        return [
            // Đang chạy: in tới bước build cho Apple Watch (khớp lastLine của job 108)
            "j-demo-108": buildScript.prefix(13).joined(separator: "\n") + "\n",
            "j-demo-107": failed,
            "j-demo-106": success,
            "j-demo-105": buildScript.prefix(7).joined(separator: "\n") + "\n✅ Succeeded\n",
            "j-demo-104": buildScript.prefix(6).joined(separator: "\n") + "\n⏹ Cancelled\n",
            "j-demo-103": "▶ Cleaning old files\nRemoved 12 DerivedData folders (8.4 GB)\n✅ Succeeded\n",
            "j-demo-102": "▶ Uploading Notes.ipa to TestFlight\n📦 App Store Connect answered 503. Try again in a few minutes.\n❌ Failed (exit 1)\n",
        ]
    }

    // swiftlint:disable line_length
    /// Tài liệu OpenAPI rút gọn: chỉ phần form build, đủ để app dựng form.
    static let openAPI = """
    {
      "openapi": "3.0.3",
      "info": { "title": "CI API (demo)", "version": "demo" },
      "paths": {
        "/jobs/build": {
          "post": {
            "summary": "Builds the app",
            "requestBody": {
              "required": true,
              "content": {
                "application/json": {
                  "schema": {
                    "type": "object",
                    "properties": {
                      "branch": { "type": "string", "description": "Branch or commit to build" },
                      "platform": { "type": "string", "description": "Platform to build for", "enum": ["iPhone", "iPad", "Mac", "Apple Watch", "Apple TV", "Apple Vision Pro", "All platforms"], "default": "All platforms" },
                      "configuration": { "type": "string", "description": "Build configuration", "enum": ["Debug", "Release"], "default": "Release" },
                      "xcode": { "type": "string", "description": "Xcode version", "enum": ["Latest release", "Latest beta"], "default": "Latest release" },
                      "release_notes": { "type": "string", "description": "What to test (shown in TestFlight)" },
                      "build_number": { "type": "integer", "description": "Build number, e.g. 42" },
                      "testflight_groups": { "type": "array", "description": "TestFlight groups, e.g. Internal", "items": { "type": "string" } },
                      "run_tests": { "type": "boolean", "description": "Run unit and UI tests first", "default": true },
                      "upload_testflight": { "type": "boolean", "description": "Upload the build to TestFlight", "default": false }
                    },
                    "required": ["branch"]
                  },
                  "example": { "branch": "main" }
                }
              }
            }
          }
        }
      }
    }
    """
    // swiftlint:enable line_length
}
