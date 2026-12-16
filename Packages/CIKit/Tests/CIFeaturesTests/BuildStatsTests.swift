import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 16: số liệu cho biểu đồ thống kê. Logic thuần nên chạy được cả bằng `swift test` trên Windows.

struct BuildStatsTests {
    /// Lịch UTC cố định: kết quả không phụ thuộc múi giờ của máy chạy test.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 2027-01-15 12:00 UTC (giữa ngày, để "cách đây vài giờ" vẫn là hôm nay).
    private let now = Date(timeIntervalSince1970: 1_800_014_400)

    private func ago(minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    /// Job xong cách đây `minutesAgo` phút, chạy `seconds` giây.
    private func job(
        _ id: String,
        _ state: JobState,
        minutesAgo: Double,
        seconds: TimeInterval = 60,
        run: Int? = nil
    ) -> Job {
        let finishedAt = ago(minutes: minutesAgo)
        return Job(id: id, state: state, startedAt: finishedAt.addingTimeInterval(-seconds),
                   finishedAt: finishedAt, runNumber: run)
    }

    private func stats(_ jobs: [Job], runLimit: Int = BuildStats.recentRunLimit) -> BuildStats {
        BuildStats(jobs: jobs, now: now, calendar: Self.calendar, recentRunLimit: runLimit)
    }

    // MARK: Đơn vị trục thời gian chạy

    @Test func shortJobsUseSeconds() {
        let result = stats([job("a", .succeeded, minutesAgo: 5, seconds: 18),
                            job("b", .succeeded, minutesAgo: 3, seconds: 119)])
        #expect(result.durationUnit == .seconds)
        #expect(result.durationUnit.divisor == 1)
    }

    @Test func longJobsUseMinutes() {
        let result = stats([job("a", .succeeded, minutesAgo: 5, seconds: 18),
                            job("b", .failed, minutesAgo: 3, seconds: 120)])
        #expect(result.durationUnit == .minutes)
        #expect(result.durationUnit.divisor == 60)
    }

    // MARK: Bỏ job chưa xong

    @Test func outcomeOnlyForFinishedJobs() {
        #expect(BuildOutcome(.succeeded) == .succeeded)
        #expect(BuildOutcome(.failed) == .failed)
        #expect(BuildOutcome(.cancelled) == .cancelled)
        #expect(BuildOutcome(.running) == nil)
        #expect(BuildOutcome(.queued) == nil)
        #expect(BuildOutcome(.unknown("paused")) == nil)
        #expect(BuildOutcome.allCases.allSatisfy { BuildOutcome($0.state) == $0 })
    }

    @Test func skipsUnfinishedJobs() {
        var running = job("r", .running, minutesAgo: 1)
        running.finishedAt = nil
        let result = stats([running, Job(id: "q", state: .queued), job("ok", .succeeded, minutesAgo: 5)])
        #expect(result.runs.map(\.id) == ["ok"])
        #expect(result.total(.succeeded) == 1)
        #expect(result.days.map(\.total).reduce(0, +) == 1)
    }

    @Test func emptyWhenNothingFinished() {
        let result = stats([Job(id: "q", state: .queued)])
        #expect(result.isEmpty)
        #expect(result.runs.isEmpty)
        #expect(result.averageDuration == nil)
        #expect(result.successRate == nil)
        #expect(result.days.count == BuildStats.dayCount)   // trục ngày vẫn đủ 7 ngày
    }

    // MARK: Cột thời gian chạy

    @Test func runsAreRecentOldestFirst() {
        // Máy chủ trả mới → cũ; biểu đồ vẽ cũ → mới (trái sang phải)
        let jobs = (1...12).map { job("j\($0)", .succeeded, minutesAgo: Double(100 - $0), run: $0) }
        let result = stats(jobs.reversed(), runLimit: 10)
        #expect(result.runs.map(\.id) == (3...12).map { "j\($0)" })
        #expect(result.runs.last?.label == "#12")
    }

    @Test func runWithoutStartOrNumber() {
        var noStart = job("cancelled-in-queue", .cancelled, minutesAgo: 3)
        noStart.startedAt = nil   // huỷ khi còn chờ: không có thời gian chạy
        let result = stats([noStart, job("j-1", .failed, minutesAgo: 2, seconds: 90)])
        #expect(result.runs.map(\.id) == ["j-1"])
        #expect(result.runs.first?.label == "j-1")   // không có số lần chạy thì dùng id
        #expect(result.runs.first?.duration == 90)
        // Vẫn được đếm theo ngày (giờ xong có), chỉ không có cột thời gian
        #expect(result.total(.cancelled) == 1)
    }

    @Test func averageSkipsCancelledRuns() throws {
        let result = stats([
            job("a", .succeeded, minutesAgo: 30, seconds: 600),
            job("b", .failed, minutesAgo: 20, seconds: 300),
            job("c", .cancelled, minutesAgo: 10, seconds: 5),
        ])
        #expect(result.runs.count == 3)   // cột huỷ vẫn được vẽ
        #expect(try #require(result.averageDuration) == 450)
    }

    // MARK: Nhóm theo ngày và tỉ lệ

    @Test func groupsByDayOldestFirst() throws {
        let result = stats([
            job("today-1", .succeeded, minutesAgo: 60),
            job("today-2", .failed, minutesAgo: 120),
            job("yesterday", .cancelled, minutesAgo: 60 * 24),
            job("six-days", .succeeded, minutesAgo: 60 * 24 * 6),
            job("too-old", .succeeded, minutesAgo: 60 * 24 * 7),   // ngoài 7 ngày
        ])
        #expect(result.days.count == 7)
        let today = Self.calendar.startOfDay(for: now)
        #expect(result.days.last?.date == today)
        #expect(result.days.first?.date == Self.calendar.date(byAdding: .day, value: -6, to: today))

        let last = try #require(result.days.last)
        #expect(last.succeeded == 1)
        #expect(last.failed == 1)
        #expect(result.days[5].cancelled == 1)
        #expect(result.days[0].succeeded == 1)
        #expect(result.days[1...4].allSatisfy { $0.total == 0 })
        #expect(result.total(.succeeded) == 2)   // job "too-old" không tính
    }

    @Test func successRateIgnoresCancelled() throws {
        let result = stats([
            job("a", .succeeded, minutesAgo: 10),
            job("b", .succeeded, minutesAgo: 20),
            job("c", .succeeded, minutesAgo: 30),
            job("d", .failed, minutesAgo: 40),
            job("e", .cancelled, minutesAgo: 50),
        ])
        #expect(try #require(result.successRate) == 0.75)
    }

    // MARK: Dữ liệu mẫu của máy chủ giả lập

    /// Máy chủ demo phải có đủ dữ liệu để biểu đồ có nội dung (ảnh 26, 27).
    @Test func demoDataFillsTheCharts() throws {
        let result = BuildStats(jobs: DemoCIServer.sampleJobs(now: now), now: now, calendar: Self.calendar)
        #expect(result.runs.count == BuildStats.recentRunLimit)
        #expect(result.runs.last?.id == "j-demo-107")   // job xong gần nhất ở bên phải
        #expect(!result.runs.contains { $0.id == "j-demo-108" })   // đang chạy: bỏ
        #expect(Set(result.runs.map(\.outcome)) == Set(BuildOutcome.allCases))
        #expect(Set(result.runs.map(\.duration)).count > 5)   // thời gian khác nhau
        #expect(result.days.filter { $0.total > 0 }.count >= 6)
        #expect(result.total(.failed) > 0)
        let rate = try #require(result.successRate)
        #expect(rate > 0.5 && rate < 1)
    }
}

// MARK: - ViewModel

@MainActor
struct StatusStatsTests {
    @Test func loadsStatsWithStatus() async throws {
        let model = StatusViewModel(api: DemoCIServer())
        await model.load()
        let stats = try #require(model.stats)
        #expect(stats.runs.last?.id == "j-demo-107")
    }

    /// Tab Máy chủ làm mới mỗi 5 giây, nhưng thống kê chỉ tải lại sau 1 phút (hoặc khi kéo để làm mới).
    @Test func reloadsStatsOncePerInterval() async throws {
        // Job mới chạy xong ngay lập tức, để thấy thống kê có cập nhật hay không
        let server = DemoCIServer(queueDelay: 0, jobDuration: 0)
        let model = StatusViewModel(api: server)
        let start = Date.now
        await model.load(now: start)

        let newJob = try await server.startBuild(["branch": .string("main")])
        await model.load(now: start.addingTimeInterval(10))
        #expect(model.stats?.runs.last?.id == "j-demo-107")   // chưa tới 1 phút: giữ số liệu cũ

        await model.load(now: start.addingTimeInterval(10), forceStats: true)
        #expect(model.stats?.runs.last?.id == newJob.id)   // kéo để làm mới: tải ngay

        let next = try await server.startBuild(["branch": .string("main")])
        await model.load(now: start.addingTimeInterval(10 + AppConfig.Stats.refreshInterval))
        #expect(model.stats?.runs.last?.id == next.id)   // đủ 1 phút: tự tải lại
    }
}
