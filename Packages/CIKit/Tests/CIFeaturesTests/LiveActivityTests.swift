import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

/// Live Activity (Bài 14): logic thuần, chạy cả trên Windows (`swift test`).
struct BuildActivityContentTests {
    private let started = Date(timeIntervalSince1970: 1_800_005_965)
    private let finished = Date(timeIntervalSince1970: 1_800_006_060)

    @Test(arguments: [
        (JobState.queued, BuildActivityPhase.queued),
        (.running, .running),
        (.succeeded, .succeeded),
        (.failed, .failed),
        (.cancelled, .cancelled),
        (.unknown("paused"), .unknown),
    ])
    func mapsEveryJobState(state: JobState, phase: BuildActivityPhase) {
        #expect(BuildActivityPhase(state) == phase)
        #expect(phase.isFinished == state.isFinished)
    }

    @Test func buildsContentStateFromJob() {
        let job = Job(id: "j-demo-111", state: .running, actionName: "xcode.build",
                      startedAt: started, lastLine: "▶ Compiling NotesKit", runNumber: 111)
        let state = BuildActivityAttributes.ContentState(job: job)
        #expect(state == .init(phase: .running, lastLine: "Compiling NotesKit", startedAt: started, finishedAt: nil))
    }

    /// Job lỗi: hiện lý do lỗi thay vì dòng log cuối.
    @Test func prefersFailureReason() {
        let job = Job(id: "a", state: .failed, startedAt: started, finishedAt: finished,
                      lastLine: "❌ Failed (exit 65)", failure: "2 tests failed")
        let state = BuildActivityAttributes.ContentState(job: job)
        #expect(state.lastLine == "2 tests failed")
        #expect(state.finishedAt == finished)
    }

    @Test func dropsEmptyLine() {
        let job = Job(id: "a", state: .queued, lastLine: "  ")
        #expect(BuildActivityAttributes.ContentState(job: job).lastLine == nil)
    }

    @Test func shortensLongLine() {
        let long = String(repeating: "x", count: 500)
        let short = BuildActivityAttributes.ContentState.shortened(long)
        #expect(short.count == BuildActivityAttributes.maxLineLength)
        #expect(short.hasSuffix("…"))
        #expect(BuildActivityAttributes.ContentState.shortened("ngắn") == "ngắn")
    }

    @Test func attributesNameTheJob() {
        let job = Job(id: "j-demo-111", state: .queued, actionName: "xcode.build", runNumber: 111)
        let attributes = BuildActivityAttributes(job: job, jobName: "Build ứng dụng")
        #expect(attributes.title == "#111 · Build ứng dụng")
        // Không có số lần chạy thì dùng id
        #expect(BuildActivityAttributes(jobID: "j-x", runNumber: nil, jobName: "xcode.build").label == "j-x")
    }

    /// Chạm vào Live Activity mở `ciapp://job/<id>`, và app đọc lại đúng link đó.
    @Test func linkOpensJob() throws {
        let attributes = BuildActivityAttributes(jobID: "j-demo-111", runNumber: 111, jobName: "Build ứng dụng")
        #expect(attributes.link == .job(id: "j-demo-111"))
        #expect(attributes.link.url.absoluteString == "ciapp://job/j-demo-111")
        #expect(DeepLink(url: attributes.link.url) == attributes.link)
    }

    /// Push của ActivityKit gửi `content-state` dạng JSON: tên khoá phải khớp ContentState.
    /// Ngày theo mặc định của JSONDecoder: số giây tính từ 1/1/2001 (giống ci/live-activity-push.apns).
    @Test func decodesPushContentState() throws {
        let json = """
        {"phase": "succeeded", "lastLine": "Succeeded", "startedAt": 821698765, "finishedAt": 821698860}
        """
        let state = try JSONDecoder().decode(BuildActivityAttributes.ContentState.self, from: Data(json.utf8))
        #expect(state.phase == .succeeded)
        #expect(state.startedAt == Date(timeIntervalSinceReferenceDate: 821_698_765))
        #expect(state.finishedAt?.timeIntervalSince(state.startedAt ?? .distantPast) == 95)

        let roundTrip = try JSONDecoder().decode(BuildActivityAttributes.ContentState.self,
                                                 from: JSONEncoder().encode(state))
        #expect(roundTrip == state)
    }
}

struct BuildActivityDismissalTests {
    private let now = Date(timeIntervalSince1970: 1_800_006_060)

    @Test func successLingersFifteenMinutes() {
        #expect(BuildActivityDismissal.forPhase(.succeeded, now: now) == .after(now.addingTimeInterval(15 * 60)))
    }

    @Test func failureStaysAsLongAsSystemAllows() {
        #expect(BuildActivityDismissal.forPhase(.failed, now: now) == .systemDefault)
    }

    @Test(arguments: [BuildActivityPhase.cancelled, .queued, .running, .unknown])
    func otherPhasesGoAwayImmediately(phase: BuildActivityPhase) {
        #expect(BuildActivityDismissal.forPhase(phase, now: now) == .immediate)
    }

    @Test func updatesOnlyWhenChangedOrAboutToGoStale() {
        let state = BuildActivityAttributes.ContentState(phase: .running, lastLine: "a", startedAt: now, finishedAt: nil)
        let fresh = RunningBuildActivity(id: "1", jobID: "j", state: state,
                                         staleDate: now.addingTimeInterval(BuildActivityAttributes.staleInterval))
        #expect(!fresh.needsUpdate(to: state, now: now))

        var changed = state
        changed.lastLine = "b"
        #expect(fresh.needsUpdate(to: changed, now: now))

        // Còn chưa tới nửa thời hạn: gửi lại để không bị đánh dấu "cũ" khi app vẫn đang mở
        let later = now.addingTimeInterval(BuildActivityAttributes.staleInterval * 0.6)
        #expect(fresh.needsUpdate(to: state, now: later))
    }
}

/// Ghi lại thay vì gọi ActivityKit.
private actor FakeBuildActivities: BuildActivityManaging {
    private(set) var current: [RunningBuildActivity]
    private(set) var updates: [BuildActivityAttributes.ContentState] = []

    init(_ current: [RunningBuildActivity]) {
        self.current = current
    }

    func running() -> [RunningBuildActivity] {
        current
    }

    func update(_ id: String, to state: BuildActivityAttributes.ContentState, staleDate: Date) {
        updates.append(state)
        current = current.map {
            $0.id == id ? RunningBuildActivity(id: id, jobID: $0.jobID, state: state, staleDate: staleDate) : $0
        }
    }

    func end(_ id: String, with state: BuildActivityAttributes.ContentState?, dismissal: BuildActivityDismissal) {
        current.removeAll { $0.id == id }
    }
}

@MainActor
struct BuildActivityWatcherTests {
    private func activity(for job: Job) -> RunningBuildActivity {
        RunningBuildActivity(id: "activity-\(job.id)", jobID: job.id,
                             state: .init(job: job), staleDate: .now.addingTimeInterval(120))
    }

    /// Máy chủ giả lập chạy job mới ngay và xong sau 1 giây (mỗi lời gọi chậm 0,12 giây như mạng thật).
    @Test func updatesThenEndsWhenBuildFinishes() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 1)
        let build = try await server.startBuild(["branch": .string("main")])
        let activities = FakeBuildActivities([activity(for: build)])
        let watcher = BuildActivityWatcher(api: server, activities: activities)

        // Job vừa tạo ở trạng thái chờ, máy chủ báo đã chạy: cập nhật
        #expect(await watcher.check() == [.updated(jobID: build.id, phase: .running)])
        // Không đổi gì: không gửi bản cập nhật thừa
        #expect(await watcher.check().isEmpty)

        try await Task.sleep(for: .milliseconds(1200))
        let now = Date.now
        let changes = await watcher.check(now: now)
        #expect(changes == [.ended(jobID: build.id, dismissal: .after(now.addingTimeInterval(15 * 60)))])
        #expect(await activities.current.isEmpty)
        #expect(await activities.updates.map(\.phase) == [.running])
    }

    @Test func endsActivityOfMissingJob() async {
        let server = DemoCIServer()
        let activities = FakeBuildActivities([activity(for: Job(id: "j-khong-co", state: .running))])
        let watcher = BuildActivityWatcher(api: server, activities: activities)

        #expect(await watcher.check() == [.ended(jobID: "j-khong-co", dismissal: .immediate)])
        #expect(await activities.current.isEmpty)
    }

    /// Job đã lỗi từ trước (j-demo-107): kết thúc ngay ở lần hỏi đầu, để iOS giữ trên màn hình khoá.
    @Test func endsFailedJobWithSystemDefault() async {
        let server = DemoCIServer()
        let activities = FakeBuildActivities([activity(for: Job(id: "j-demo-107", state: .running))])
        let watcher = BuildActivityWatcher(api: server, activities: activities)

        #expect(await watcher.check() == [.ended(jobID: "j-demo-107", dismissal: .systemDefault)])
    }
}
