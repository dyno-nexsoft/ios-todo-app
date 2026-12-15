import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 23: logic thuần của làm mới nền. Chạy được cả bằng `swift test` trên Windows.
// Phần gọi iOS (BGTaskScheduler) không thử được ở đây: xem BackgroundInfoPlistTests (CI) và
// UI test BackgroundRefreshTests (giả lập iOS đánh thức app).

/// Mỗi test một kho UserDefaults riêng.
private func makeSeenJobsStore() throws -> SeenJobsStore {
    let defaults = try #require(UserDefaults(suiteName: "test-seen-\(UUID().uuidString)"))
    return SeenJobsStore(defaults: defaults)
}

private func job(_ id: String, _ state: JobState) -> Job {
    Job(id: id, state: state)
}

struct SeenJobsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func keepsOnlyUnfinishedIDsSorted() {
        let seen = SeenJobs(jobs: [job("b", .running), job("c", .succeeded), job("a", .queued)], seenAt: now)
        #expect(seen.unfinishedIDs == ["a", "b"])
    }

    @Test func reportsJobsThatFinishedSinceLastLook() {
        let seen = SeenJobs(jobs: [job("a", .running), job("b", .queued), job("c", .failed)], seenAt: now)
        let current = [job("a", .succeeded), job("b", .queued), job("c", .failed), job("d", .failed)]
        let finished = JobWatch.newlyFinished(since: seen, current: current, now: now.addingTimeInterval(60))
        #expect(finished.map(\.id) == ["a"])
    }

    /// Chưa thấy lần nào: chỉ ghi nhận, không báo.
    @Test func reportsNothingWithoutBaseline() {
        let finished = JobWatch.newlyFinished(since: nil, current: [job("a", .succeeded)], now: now)
        #expect(finished.isEmpty)
    }

    /// Lần thấy quá cũ (hơn 24 giờ): không báo dồn job xong từ lâu.
    @Test func ignoresStaleBaseline() {
        let seen = SeenJobs(jobs: [job("a", .running)], seenAt: now)
        let current = [job("a", .succeeded)]
        let justInTime = now.addingTimeInterval(SeenJobs.maximumAge)
        let tooLate = now.addingTimeInterval(SeenJobs.maximumAge + 1)
        #expect(JobWatch.newlyFinished(since: seen, current: current, now: justInTime).map(\.id) == ["a"])
        #expect(JobWatch.newlyFinished(since: seen, current: current, now: tooLate).isEmpty)
    }

    @Test func storeRoundTripsAndClears() throws {
        let store = try makeSeenJobsStore()
        #expect(store.load() == nil)

        let seen = SeenJobs(jobs: [job("a", .running)], seenAt: now)
        store.save(seen)
        #expect(store.load() == seen)

        store.clear()
        #expect(store.load() == nil)
    }

    /// Khoá đã lưu trên máy người dùng: đổi tên là mất lần thấy cũ.
    @Test func storageKeyIsStable() {
        #expect(SeenJobsStore.key == "background.seenJobs.v1")
    }
}

struct BackgroundRefreshRuleTests {
    @Test func schedulesFifteenMinutesLater() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(BackgroundRefresh.earliestBeginDate(after: now) == now.addingTimeInterval(15 * 60))
    }

    /// Phải trùng `BGTaskSchedulerPermittedIdentifiers` trong Config/CIApp-Info.plist.
    @Test func taskIdentifierIsStable() {
        #expect(BackgroundRefresh.taskIdentifier == AppIdentifiers.app + ".refresh")
    }

    @Test func notifiesNothingWhenSwitchIsOff() {
        #expect(BackgroundRefresh.jobsToNotify([job("a", .failed)], notificationsEnabled: false).isEmpty)
    }

    /// Job lỗi lên trước, giữ thứ tự máy chủ trong từng nhóm, tối đa 5 thông báo.
    @Test func failedFirstAndLimited() {
        let finished = [
            job("s1", .succeeded), job("f1", .failed), job("c1", .cancelled), job("s2", .succeeded),
            job("f2", .failed), job("s3", .succeeded), job("s4", .succeeded),
        ]
        let picked = BackgroundRefresh.jobsToNotify(finished, notificationsEnabled: true)
        #expect(picked.map(\.id) == ["f1", "f2", "s1", "c1", "s2"])
        #expect(picked.count == BackgroundRefresh.maximumNotifications)
    }
}

/// Ghi lại các job được báo thay vì gửi thông báo thật.
private actor BackgroundRecordingNotifier: JobFinishNotifying {
    private(set) var jobs: [Job] = []

    func jobFinished(_ job: Job) {
        jobs.append(job)
    }
}

/// Ghi lại bản tóm tắt gửi cho widget.
@MainActor
private final class BackgroundRecordingPublisher: JobSummaryPublishing {
    private(set) var published: [JobSummary] = []

    func publish(_ summary: JobSummary) {
        published.append(summary)
    }
}

@MainActor
struct BackgroundRefresherTests {
    /// Lần chạy nền đầu tiên chỉ ghi nhận; build xong giữa hai lần thì lần sau báo, cập nhật widget.
    @Test func notifiesJobThatFinishedWhileAppWasClosed() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0.3)
        let notifier = BackgroundRecordingNotifier()
        let publisher = BackgroundRecordingPublisher()
        let seenJobs = try makeSeenJobsStore()
        let refresher = BackgroundRefresher(api: server, notifier: notifier, summaryPublisher: publisher,
                                            seenJobs: seenJobs, notificationsEnabled: true)

        #expect(await refresher.run() == [])
        #expect(seenJobs.load() != nil)

        let build = try await server.startBuild(["branch": .string("main")])
        #expect(await refresher.run() == [])   // đang chạy: ghi vào lần thấy
        #expect(seenJobs.load()?.unfinishedIDs.contains(build.id) == true)

        try await Task.sleep(for: .milliseconds(500))
        let notified = try #require(await refresher.run())

        #expect(notified.map(\.id) == [build.id])
        #expect(await notifier.jobs.map(\.id) == [build.id])
        #expect(seenJobs.load()?.unfinishedIDs.contains(build.id) == false)
        #expect(publisher.published.count == 3)
        #expect(await refresher.run() == [])   // không báo lại
    }

    /// Công tắc thông báo tắt: vẫn cập nhật widget và lần thấy, không báo gì.
    @Test func updatesWidgetWithoutNotifyingWhenSwitchIsOff() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0.2)
        let notifier = BackgroundRecordingNotifier()
        let publisher = BackgroundRecordingPublisher()
        let seenJobs = try makeSeenJobsStore()
        let refresher = BackgroundRefresher(api: server, notifier: notifier, summaryPublisher: publisher,
                                            seenJobs: seenJobs, notificationsEnabled: false)

        await refresher.run()
        _ = try await server.startBuild(["branch": .string("main")])
        await refresher.run()
        try await Task.sleep(for: .milliseconds(400))

        #expect(await refresher.run() == [])
        #expect(await notifier.jobs.isEmpty)
        #expect(publisher.published.count == 3)
    }

    /// Mất mạng: trả `nil`, giữ nguyên lần thấy cũ để lần sau so sánh.
    @Test func keepsBaselineWhenOffline() async throws {
        let seenJobs = try makeSeenJobsStore()
        let seen = SeenJobs(unfinishedIDs: ["j-demo-108"], seenAt: .now)
        seenJobs.save(seen)
        let refresher = BackgroundRefresher(api: DemoCIServer(isOffline: true), notifier: BackgroundRecordingNotifier(),
                                            summaryPublisher: nil, seenJobs: seenJobs, notificationsEnabled: true)

        #expect(await refresher.run() == nil)
        #expect(seenJobs.load() == seen)
    }

    /// Vòng theo dõi lúc app mở và lần chạy nền dùng chung lần thấy: job vòng theo dõi đã báo thì
    /// lần chạy nền không báo lại.
    @Test func doesNotRepeatWhatForegroundWatcherReported() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0.3)
        let seenJobs = try makeSeenJobsStore()
        let foreground = BackgroundRecordingNotifier()
        let background = BackgroundRecordingNotifier()
        let watcher = JobWatcher(api: server, notifier: foreground, seenJobs: seenJobs)
        let refresher = BackgroundRefresher(api: server, notifier: background, summaryPublisher: nil,
                                            seenJobs: seenJobs, notificationsEnabled: true)

        await watcher.check()
        let build = try await server.startBuild(["branch": .string("main")])
        await watcher.check()
        try await Task.sleep(for: .milliseconds(500))

        #expect(await watcher.check().map(\.id) == [build.id])
        #expect(await refresher.run() == [])
        #expect(await background.jobs.isEmpty)
    }

    /// Ngược lại: app vào nền lúc build còn chạy, lần chạy nền báo. Vòng theo dõi tạo lại khi app mở
    /// lại (RAM trống) đọc lần thấy trên máy nên không báo lại.
    @Test func recreatedWatcherDoesNotRepeatBackgroundReport() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0.3)
        let seenJobs = try makeSeenJobsStore()
        let background = BackgroundRecordingNotifier()
        let refresher = BackgroundRefresher(api: server, notifier: background, summaryPublisher: nil,
                                            seenJobs: seenJobs, notificationsEnabled: true)

        await JobWatcher(api: server, notifier: BackgroundRecordingNotifier(), seenJobs: seenJobs).check()
        let build = try await server.startBuild(["branch": .string("main")])
        await JobWatcher(api: server, notifier: BackgroundRecordingNotifier(), seenJobs: seenJobs).check()
        try await Task.sleep(for: .milliseconds(500))

        #expect(await refresher.run()?.map(\.id) == [build.id])

        let foreground = BackgroundRecordingNotifier()
        #expect(await JobWatcher(api: server, notifier: foreground, seenJobs: seenJobs).check().isEmpty)
        #expect(await foreground.jobs.isEmpty)
    }
}
