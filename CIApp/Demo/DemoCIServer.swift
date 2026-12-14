import Foundation

/// Máy chủ CI GIẢ LẬP, chạy ngay trong app.
///
/// Dùng cho: nút "Dùng thử với dữ liệu mẫu", UI test và ảnh chụp trên GitHub Actions
/// (máy macOS của GitHub không vào được mạng nội bộ của bạn), và Xcode Preview.
///
/// `actor`: nhiều màn hình cùng gọi (danh sách tự làm mới, log đang chạy…), actor đảm bảo
/// mỗi lúc chỉ một lời gọi được đọc/ghi dữ liệu bên trong, không bị tranh chấp (data race).
///
/// Dữ liệu chỉ là ví dụ chung chung, không chứa thông tin nội bộ của máy chủ thật.
actor DemoCIServer: CIAPI {
    static let shared = DemoCIServer()

    private var jobs: [Job]
    private var logs: [String: String]
    /// Job tạo trong phiên demo (build mới, chạy lại): trạng thái tự đổi theo thời gian.
    private var simulated: Set<String> = []
    private var nextRun = 110
    private let bootedAt: Date

    init(now: Date = .now) {
        bootedAt = now
        jobs = Self.sampleJobs(now: now)
        logs = Self.sampleLogs()
    }

    // MARK: - CIAPI

    func health() async throws -> ServerHealth {
        try await latency()
        return ServerHealth(
            ok: true,
            appVersion: "demo",
            uptimeSeconds: 93_784,
            hostname: "ci-demo.local",
            services: [
                .init(id: "git", name: "Git", state: "up"),
                .init(id: "tracker", name: "Issue tracker", state: "up"),
                .init(id: "distribution", name: "App distribution", state: "up"),
                .init(id: "ai", name: "AI review", state: "down"),
            ])
    }

    func status() async throws -> ServerStatus {
        try await latency()
        let all = currentJobs()
        return ServerStatus(
            running: all.filter { $0.state == .running },
            queued: all.filter { $0.state == .queued })
    }

    func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage {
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

    func job(id: String) async throws -> Job {
        try await latency()
        guard let job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        return job
    }

    func log(id: String, offset: Int) async throws -> LogChunk {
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

    func cancel(id: String) async throws -> Job {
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

    func retry(id: String) async throws -> Job {
        try await latency()
        guard let original = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        return enqueue(action: original.actionName ?? "ci.build", params: original.actionParams ?? [:])
    }

    func promote(id: String) async throws -> Job {
        try await latency()
        guard var job = currentJobs().first(where: { $0.id == id }) else { throw notFound(id) }
        guard job.state == .queued else {
            throw CIError.server(status: 409, code: "job.not_queued", message: "Job `\(id)` is not queued.")
        }
        job.promoted = true
        job.state = .running
        job.startedAt = .now
        job.machine = "builder-2"
        job.lastLine = "▶ Started"
        replace(job)
        return job
    }

    func startBuild(_ parameters: [String: JSONValue]) async throws -> Job {
        try await latency()
        guard parameters["app"]?.stringValue?.isEmpty == false else {
            throw CIError.server(status: 400, code: "params.invalid", message: "`app` is required.")
        }
        var params = parameters
        params["platform"] = params["platform"] ?? .string("android,ios")
        params["environment"] = params["environment"] ?? .string("dev")
        return enqueue(action: "ci.build", params: params)
    }

    func openAPISpec() async throws -> Data {
        try await latency()
        return Data(Self.openAPI.utf8)
    }

    // MARK: - Mô phỏng

    /// Chậm một chút như mạng thật, để thấy được trạng thái "đang tải".
    private func latency() async throws {
        try await Task.sleep(for: .milliseconds(120))
    }

    private func notFound(_ id: String) -> CIError {
        .server(status: 404, code: "job.unknown", message: "Job `\(id)` not found.")
    }

    private func enqueue(action: String, params: [String: JSONValue]) -> Job {
        nextRun += 1
        let job = Job(
            id: "j-demo-\(nextRun)",
            state: .queued,
            command: "bash ./scripts/\(action.replacingOccurrences(of: "ci.", with: "")).sh",
            actionName: action,
            actionParams: params,
            createdBy: "demo",
            promoted: false,
            createdAt: .now,
            runNumber: nextRun)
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

    /// Job tạo trong phiên demo: chờ 4 giây → chạy 40 giây → thành công.
    private func currentJobs(now: Date = .now) -> [Job] {
        for id in simulated {
            guard let index = jobs.firstIndex(where: { $0.id == id }),
                  let createdAt = jobs[index].createdAt
            else { continue }
            var job = jobs[index]
            let startAt = job.startedAt ?? createdAt.addingTimeInterval(4)
            let finishAt = startAt.addingTimeInterval(40)
            if now >= finishAt {
                job.state = .succeeded
                job.startedAt = startAt
                job.finishedAt = finishAt
                job.exitCode = 0
                job.machine = job.machine ?? "builder-1"
                job.lastLine = "✅ Succeeded"
                logs[id] = Self.buildScript.joined(separator: "\n") + "\n"
                simulated.remove(id)
            } else if now >= startAt {
                job.state = .running
                job.startedAt = startAt
                job.machine = job.machine ?? "builder-1"
                job.lastLine = job.lastLine ?? "▶ Started"
            }
            jobs[index] = job
        }
        return jobs
    }
}

// MARK: - Dữ liệu mẫu

extension DemoCIServer {
    static func sampleJobs(now: Date) -> [Job] {
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        let build: [String: JSONValue] = [
            "app": .string("develop"), "backend": .string("develop"),
            "platform": .string("android,ios"), "environment": .string("dev"),
        ]

        var list: [Job] = [
            Job(id: "j-demo-109", state: .queued, command: "bash ./scripts/build.sh --platform ios",
                actionName: "ci.build",
                actionParams: ["app": .string("feature/login"), "backend": .string("develop"),
                               "platform": .string("ios"), "environment": .string("test")],
                createdBy: "minh.tran", promoted: false, createdAt: ago(1), runNumber: 109),
            Job(id: "j-demo-108", state: .running, command: "bash ./scripts/build.sh --platform android,ios",
                actionName: "ci.build", actionParams: build, createdBy: "an.nguyen", promoted: false,
                createdAt: ago(4), startedAt: ago(3.8), lastLine: "▶ Building iOS (xcodebuild archive)",
                runNumber: 108, machine: "builder-1"),
            Job(id: "j-demo-107", state: .failed, command: "bash ./scripts/build.sh --platform android",
                actionName: "ci.build",
                actionParams: ["app": .string("feature/profile"), "backend": .string("develop"),
                               "platform": .string("android"), "environment": .string("dev")],
                createdBy: "linh.pham", promoted: false,
                createdAt: ago(26), startedAt: ago(25.5), finishedAt: ago(20), exitCode: 1,
                lastLine: "❌ Failed (exit 1)", runNumber: 107, machine: "builder-2",
                failure: "🔍 Analyzing: found 3 error(s) in lib. Fix them in the branch, push, then run the job again.",
                timedOut: false),
            Job(id: "j-demo-106", state: .succeeded, command: "bash ./scripts/build.sh --platform android,ios",
                actionName: "ci.build", actionParams: build, createdBy: "an.nguyen", promoted: false,
                createdAt: ago(75), startedAt: ago(74), finishedAt: ago(62), exitCode: 0,
                lastLine: "✅ Succeeded", runNumber: 106, machine: "builder-1"),
            Job(id: "j-demo-105", state: .succeeded, command: "bash ./scripts/gen.sh",
                actionName: "ci.gen", actionParams: [:], createdBy: "CI Bot", promoted: false,
                createdAt: ago(130), startedAt: ago(130), finishedAt: ago(129.3), exitCode: 0,
                lastLine: "✅ Succeeded", runNumber: 105, machine: "builder-2"),
            Job(id: "j-demo-104", state: .cancelled, command: "bash ./scripts/build.sh --platform ios",
                actionName: "ci.build", actionParams: build, createdBy: "minh.tran", promoted: false,
                createdAt: ago(190), startedAt: ago(189), finishedAt: ago(186),
                lastLine: "⏹ Cancelled", runNumber: 104, machine: "builder-1"),
            Job(id: "j-demo-103", state: .succeeded, command: "bash ./scripts/clean.sh --files",
                actionName: "ci.clean", actionParams: ["mode": .string("files")], createdBy: "CI Bot",
                promoted: false, createdAt: ago(300), startedAt: ago(300), finishedAt: ago(299.9),
                exitCode: 0, lastLine: "✅ Succeeded", runNumber: 103, machine: "builder-2"),
            Job(id: "j-demo-102", state: .failed, command: "bash ./scripts/upload.sh --platform ios",
                actionName: "ci.upload", actionParams: ["job": .string("j-demo-099")],
                createdBy: "linh.pham", promoted: false,
                createdAt: ago(1_440), startedAt: ago(1_440), finishedAt: ago(1_438), exitCode: 2,
                lastLine: "❌ Failed (exit 2)", runNumber: 102, machine: "builder-1",
                failure: "📦 Uploading: the distribution server answered 503. Try again in a few minutes."),
        ]

        // Thêm job cũ để thử cuộn tải thêm trang (mỗi trang 30 job)
        for offset in 0..<40 {
            let number = 101 - offset
            let start = ago(Double(1_500 + offset * 180))
            list.append(Job(
                id: "j-demo-\(number)", state: .succeeded, command: "bash ./scripts/build.sh",
                actionName: offset.isMultiple(of: 3) ? "ci.clean" : "ci.build",
                actionParams: offset.isMultiple(of: 3) ? ["mode": .string("files")] : build,
                createdBy: offset.isMultiple(of: 3) ? "CI Bot" : "an.nguyen", promoted: false,
                createdAt: start, startedAt: start, finishedAt: start.addingTimeInterval(600),
                exitCode: 0, lastLine: "✅ Succeeded", runNumber: number, machine: "builder-1"))
        }
        return list
    }

    /// Các dòng log của một lần build thành công. Có cả mã màu ANSI (xem `LogText.stripANSI`).
    static let buildScript: [String] = [
        "▶ Job started on builder-1",
        "$ git fetch origin develop",
        "✔ app @ 3f2a9c1 (develop)",
        "✔ backend @ 81be004 (develop)",
        "▶ Resolving dependencies",
        "Resolving dependencies... (2.4s)",
        "Got dependencies!",
        "▶ Analyzing",
        "\u{1B}[32m✔ No issues found! (ran in 18.2s)\u{1B}[0m",
        "▶ Running unit tests",
        "00:41 +312: All tests passed!",
        "▶ Building Android",
        "Running Gradle task 'assembleRelease'...    96.3s",
        "✔ Built app-release.apk (48.2MB)",
        "▶ Building iOS (xcodebuild archive)",
        "Running pod install...                        7.9s",
        "Running Xcode build...",
        "Xcode build done.                            212.4s",
        "✔ Built App.ipa (61.7MB)",
        "▶ Uploading to App distribution",
        "✔ Android: release 1.4.2 (108) uploaded",
        "✔ iOS: release 1.4.2 (108) uploaded",
        "✅ Succeeded",
    ]

    static func sampleLogs() -> [String: String] {
        let success = buildScript.joined(separator: "\n") + "\n"
        let failed = (Array(buildScript.prefix(8)) + [
            "Analyzing lib...",
            "  error • Undefined name 'userId' • lib/features/profile/profile_page.dart:42:17 • undefined_identifier",
            "  error • The method 'fetchAvatar' isn't defined for the type 'ProfileRepository' • lib/features/profile/profile_bloc.dart:88:23 • undefined_method",
            "  error • Missing required argument 'id' • lib/features/profile/widgets/header.dart:15:9 • missing_required_argument",
            "3 issues found. (ran in 21.7s)",
            "🔍 Analyzing: found 3 error(s) in lib. Fix them in the branch, push, then run the job again.",
            "❌ Failed (exit 1)",
        ]).joined(separator: "\n") + "\n"

        return [
            "j-demo-108": buildScript.prefix(15).joined(separator: "\n") + "\n",
            "j-demo-107": failed,
            "j-demo-106": success,
            "j-demo-105": "▶ Generating proto and API docs\n✔ 42 files written\n✅ Succeeded\n",
            "j-demo-104": buildScript.prefix(6).joined(separator: "\n") + "\n⏹ Cancelled\n",
            "j-demo-103": "▶ Cleaning old files\nRemoved 12 builds (8.4 GB)\n✅ Succeeded\n",
            "j-demo-102": "▶ Uploading App.ipa\n📦 Uploading: the distribution server answered 503. Try again in a few minutes.\n❌ Failed (exit 2)\n",
        ]
    }

    /// Tài liệu OpenAPI rút gọn: chỉ phần form build, đủ để app dựng form.
    static let openAPI = """
    {
      "openapi": "3.0.3",
      "info": { "title": "CI API (demo)", "version": "demo" },
      "paths": {
        "/jobs/build": {
          "post": {
            "summary": "Builds the application",
            "requestBody": {
              "required": true,
              "content": {
                "application/json": {
                  "schema": {
                    "type": "object",
                    "properties": {
                      "app": { "type": "string", "description": "Branch or commit of the app repository" },
                      "backend": { "type": "string", "description": "Branch or commit of the backend repository" },
                      "platform": { "type": "string", "description": "Build platform", "enum": ["android", "ios", "android,ios"], "default": "android,ios" },
                      "environment": { "type": "string", "description": "Build environment", "enum": ["dev", "test"], "default": "dev" },
                      "release_notes": { "type": "string", "description": "Release notes" },
                      "tickets": { "type": "array", "description": "Tickets it fixes, e.g. bug-1234", "items": { "type": "string" } },
                      "build_number": { "type": "integer", "description": "Build number, e.g. 42" },
                      "skip_distribution": { "type": "boolean", "description": "Do not upload the build", "default": false },
                      "runs_on": { "type": "string", "description": "Machine to run on", "enum": ["builder-1", "builder-2"] }
                    },
                    "required": ["app", "backend"]
                  },
                  "example": { "app": "develop", "backend": "develop" }
                }
              }
            }
          }
        }
      }
    }
    """
}
