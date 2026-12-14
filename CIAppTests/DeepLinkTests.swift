import Foundation
import Testing
@testable import CIApp

// Bài 9: deep link, điều hướng từ ngoài vào, theo dõi job để gửi thông báo.
// Toàn logic thuần nên chạy được cả bằng `swift test` trên Windows.

struct DeepLinkTests {
    @Test func parsesJobLink() throws {
        let url = try #require(URL(string: "ciapp://job/j-demo-107"))
        #expect(DeepLink(url: url) == .job(id: "j-demo-107"))
    }

    /// Scheme và host không phân biệt chữ hoa (iOS cũng vậy), id thì giữ nguyên.
    @Test func ignoresCaseOfSchemeAndHost() throws {
        let url = try #require(URL(string: "CIApp://JOB/J-Demo-107"))
        #expect(DeepLink(url: url) == .job(id: "J-Demo-107"))
    }

    @Test(arguments: AppTab.allCases)
    func parsesEveryTab(tab: AppTab) throws {
        let url = try #require(URL(string: "ciapp://\(tab.rawValue)"))
        #expect(DeepLink(url: url) == .tab(tab))
    }

    /// Link lạ hoặc sai dạng: bỏ qua, không mở màn hình sai.
    @Test(arguments: [
        "https://job/j-demo-107",          // scheme khác
        "ciapp://unknown",                 // tab không có
        "ciapp://job",                     // thiếu id
        "ciapp://job/",                    // id rỗng
        "ciapp://job/a/b",                 // thừa phần
        "ciapp://build/extra",             // tab không nhận thêm phần
        "ciapp:job/j-demo-107",            // thiếu "//" nên không có host
    ])
    func rejectsInvalidLinks(text: String) throws {
        let url = try #require(URL(string: text))
        #expect(DeepLink(url: url) == nil)
    }

    /// Dựng URL rồi phân tích lại phải ra đúng link ban đầu, kể cả id có ký tự đặc biệt.
    @Test(arguments: [
        DeepLink.job(id: "j-demo-107"),
        .job(id: "build 42#ios"),
        .tab(.jobs),
        .tab(.settings),
    ])
    func roundTrips(link: DeepLink) {
        #expect(DeepLink(url: link.url) == link)
    }

    @Test func buildsExpectedURL() {
        #expect(DeepLink.job(id: "j-demo-107").url.absoluteString == "ciapp://job/j-demo-107")
        #expect(DeepLink.tab(.build).url.absoluteString == "ciapp://build")
    }
}

@MainActor
struct AppRouterTests {
    @Test func jobLinkSwitchesToJobsTabAndReplacesStack() {
        let router = AppRouter(selectedTab: .settings)
        router.jobsPath = [.jobID("old-1"), .jobID("old-2")]

        router.open(.job(id: "j-demo-107"))

        #expect(router.selectedTab == .jobs)
        #expect(router.jobsPath == [.jobID("j-demo-107")])
    }

    /// Mở tab khác không đụng tới các màn đang mở trong tab Job.
    @Test func tabLinkKeepsJobsStack() {
        let router = AppRouter()
        router.jobsPath = [.jobID("j-demo-107")]

        router.open(.tab(.build))

        #expect(router.selectedTab == .build)
        #expect(router.jobsPath == [.jobID("j-demo-107")])
    }

    @Test func resetClearsJobsStack() {
        let router = AppRouter()
        router.open(.job(id: "j-demo-107"))
        router.resetJobs()
        #expect(router.jobsPath.isEmpty)
    }
}

struct JobWatchTests {
    /// Các trường khác của Job là Optional, memberwise init cho chúng mặc định `nil`.
    private func job(_ id: String, _ state: JobState) -> Job {
        Job(id: id, state: state)
    }

    @Test func reportsOnlyJobsThatJustFinished() {
        let previous = [job("a", .running), job("b", .queued), job("c", .failed), job("d", .running)]
        let current = [
            job("a", .succeeded),   // vừa xong → báo
            job("b", .failed),      // chờ → lỗi luôn → báo
            job("c", .failed),      // đã lỗi từ trước → không báo lại
            job("d", .running),     // vẫn chạy
            job("e", .succeeded),   // lần trước chưa thấy → không báo
        ]
        let finished = JobWatch.newlyFinished(previous: previous, current: current)
        #expect(finished.map(\.id) == ["a", "b"])
    }

    @Test func cancelledCountsAsFinished() {
        let finished = JobWatch.newlyFinished(previous: [job("a", .running)], current: [job("a", .cancelled)])
        #expect(finished.map(\.id) == ["a"])
    }
}

/// Ghi lại các job được báo thay vì gửi thông báo thật.
private actor RecordingNotifier: JobFinishNotifying {
    private(set) var jobs: [Job] = []

    func jobFinished(_ job: Job) {
        jobs.append(job)
    }
}

@MainActor
struct JobWatcherTests {
    /// Máy chủ giả lập chạy job mới ngay và xong sau 0,3 giây.
    @Test func notifiesWhenBuildFinishes() async throws {
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0.3)
        let notifier = RecordingNotifier()
        let watcher = JobWatcher(api: server, notifier: notifier)

        // Lần hỏi đầu chỉ ghi nhận, không báo gì (các job mẫu đã xong từ trước)
        #expect(await watcher.check().isEmpty)

        let build = try await server.startBuild(["branch": .string("main")])
        #expect(await watcher.check().isEmpty)   // đang chạy

        try await Task.sleep(for: .milliseconds(500))
        let finished = await watcher.check()

        #expect(finished.map(\.id) == [build.id])
        #expect(finished.first?.state == .succeeded)
        #expect(await notifier.jobs.map(\.id) == [build.id])

        #expect(await watcher.check().isEmpty)   // không báo lại lần nữa
    }
}
