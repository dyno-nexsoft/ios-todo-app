import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 26: Swift Concurrency nâng cao (TaskGroup, huỷ, debounce). Chỗ nào cần chờ (debounce 300 ms, chu kỳ
// đọc log 2 giây) đều dùng đồng hồ giả (`ManualClock`), nên kết quả không phụ thuộc máy nhanh hay chậm.
// Test log trực tiếp của hub nằm ở LiveLogHubTests.swift.

// MARK: - TaskGroup có giới hạn (Concurrently)

/// Đếm số việc đang chạy cùng lúc. `actor`: nhiều task con cùng tăng giảm một biến.
private actor InFlightCounter {
    private(set) var current = 0
    private(set) var peak = 0
    private(set) var started = 0

    func enter() {
        current += 1
        started += 1
        peak = max(peak, current)
    }

    func leave() { current -= 1 }
}

struct ConcurrentlyTests {
    @Test func neverRunsMoreThanLimit() async throws {
        let clock = ManualClock()
        let counter = InFlightCounter()
        let work = Task {
            try await Concurrently.results(for: Array(0..<7), maxConcurrent: 3) { key in
                await counter.enter()
                try await clock.sleep(for: .seconds(1))
                await counter.leave()
                return key * 10
            }
        }

        await clock.waitForSleepers(count: 3)
        for _ in 0..<1_000 { await Task.yield() }
        #expect(await counter.started == 3)   // việc thứ 4 chưa được mở

        clock.advance(by: .seconds(1))   // 3 việc xong → mở 3 việc kế tiếp
        await clock.waitForSleepers(count: 3)
        #expect(await counter.started == 6)

        clock.advance(by: .seconds(1))
        await clock.waitForSleepers(count: 1)
        clock.advance(by: .seconds(1))

        let results = try await work.value
        #expect(results.count == 7)
        #expect(try results[6]?.get() == 60)
        #expect(await counter.peak == 3)
    }

    /// Một việc lỗi không làm hỏng các việc khác.
    @Test func collectsEachFailureSeparately() async throws {
        let results = try await Concurrently.results(for: Array(1...6), maxConcurrent: 2) { key in
            if key.isMultiple(of: 2) { throw CIError.transport("job \(key)") }
            return key
        }
        #expect(results.count == 6)
        for key in 1...6 {
            if key.isMultiple(of: 2) {
                #expect(throws: CIError.transport("job \(key)")) { try results[key]?.get() }
            } else {
                #expect(try results[key]?.get() == key)
            }
        }
    }

    /// Task bị huỷ: không mở thêm việc mới, ném CancellationError.
    @Test func stopsStartingWorkWhenCancelled() async {
        let counter = InFlightCounter()
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }   // huỷ chính Task này trước khi bắt đầu
            return try await Concurrently.results(for: Array(0..<10), maxConcurrent: 2) { key in
                await counter.enter()
                return key
            }
        }
        await #expect(throws: CancellationError.self) { try await work.value }
        #expect(await counter.started <= 2)
    }
}

// MARK: - Tìm trong log (huỷ, debounce)

struct LogSearchTests {
    private let lines = ["▶ Building for iPhone", "Lỗi biên dịch: thiếu dấu ;", "Executed 214 tests", "build xong"]

    @Test func findsLinesIgnoringCaseAndDiacritics() throws {
        #expect(try LogSearch.matches(in: lines, query: "loi") == [1])
        #expect(try LogSearch.matches(in: lines, query: "BUILD") == [0, 3])
        #expect(try LogSearch.matches(in: lines, query: "build iphone") == [0])   // đủ mọi từ
        #expect(try LogSearch.matches(in: lines, query: "   ") == [])
        #expect(!LogSearch.isActive("  "))
    }

    /// Code chạy lâu tự kiểm tra cờ huỷ (`Task.checkCancellation`) và dừng sớm.
    @Test func stopsWhenTaskIsCancelled() async {
        let many = Array(repeating: "▶ Building for iPhone", count: 5_000)
        let search = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try LogSearch.matches(in: many, query: "iphone")
        }
        await #expect(throws: CancellationError.self) { try await search.value }
    }
}

// MARK: - LogViewModel: log trực tiếp và debounce ô tìm kiếm

@MainActor
struct LiveLogViewModelTests {
    @Test func searchWaitsUntilTypingStops() async throws {
        let clock = ManualClock()
        let model = LogViewModel(api: DemoCIServer(), jobID: "j-demo-107", isFinished: true, clock: clock)
        await model.follow()

        // Gõ ba phím liền nhau: hai lần tìm đầu bị huỷ trước khi kịp chờ
        model.searchText = "t"
        model.searchText = "te"
        model.searchText = "testmerge"
        await clock.waitForSleepers()
        #expect(clock.pendingSleeperCount == 1)

        clock.advance(by: .milliseconds(299))
        #expect(model.matchingLines == nil)   // chưa đủ 300 ms: chưa tìm
        #expect(clock.pendingSleeperCount == 1)

        clock.advance(by: .milliseconds(1))
        await model.searchTask?.value
        let found = try #require(model.matchingLines).map { model.buffer.displayLines[$0] }
        #expect(found.count == 1)
        #expect(found.first?.contains("testMergeKeepsNewest") == true)

        model.searchText = " "   // xoá chữ: hiện lại mọi dòng ngay, không chờ
        #expect(model.matchingLines == nil)
        #expect(clock.pendingSleeperCount == 0)
    }

    @Test func followsRunningJobAndSearchesNewLines() async throws {
        let api = ScriptedCIAPI(log: "▶ Building for iPhone\n")
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        let model = LogViewModel(api: api, jobID: "j", isFinished: false, liveLogs: hub, clock: clock)
        let following = Task { await model.follow() }

        await eventually { model.updateCount == 1 }
        #expect(model.buffer.lines == ["▶ Building for iPhone"])
        #expect(!model.isFinished)

        model.searchText = "building"
        await clock.waitForSleepers(count: 2)   // vòng đọc log + lần chờ debounce
        clock.advance(by: LogViewModel.searchDebounce)
        await model.searchTask?.value
        #expect(model.matchingLines == [0])

        // Dòng mới đến trong lúc đang tìm: tìm lại ngay, không chờ debounce
        await api.append("▶ Building for iPad\n")
        await api.setState(.succeeded)
        clock.advance(by: .seconds(2))
        await eventually { model.updateCount == 2 }
        await model.searchTask?.value
        #expect(model.matchingLines == [0, 1])

        // Lần đọc sau không có gì mới, job đã xong → stream kết thúc, `follow()` trả về
        await clock.waitForSleepers()
        clock.advance(by: .seconds(2))
        await following.value
        #expect(model.isFinished)
        #expect(await hub.activeFeedCount == 0)
    }
}

extension LiveLogViewModelTests {
    /// View hiện lại (chuyển tab rồi quay về): `.task` gọi `follow()` lần nữa trên cùng ViewModel.
    /// Hub phát lại log từ đầu, ViewModel phải thay chứ không nối thêm (không lặp dòng).
    @Test func followingAgainDoesNotDuplicateLines() async {
        let api = ScriptedCIAPI(log: "a\nb\n")
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        // Mục "Log trực tiếp" vẫn đang nghe, nên feed còn sống và lần sau được phát lại từ bộ đệm
        let detail = await hub.events(jobID: "j")
        let detailScreen = Task {
            for await _ in detail {}
        }
        let model = LogViewModel(api: api, jobID: "j", isFinished: false, liveLogs: hub, clock: clock)

        let first = Task { await model.follow() }
        await eventually { model.updateCount == 1 }
        first.cancel()   // rời màn hình
        await first.value

        let second = Task { await model.follow() }   // quay lại
        await eventually { model.updateCount == 2 }
        #expect(model.buffer.lines == ["a", "b"])
        #expect(await api.logCalls == 1)   // phát lại từ bộ đệm, không hỏi máy chủ thêm

        second.cancel()
        await second.value
        detailScreen.cancel()
        await detailScreen.value
    }
}

// MARK: - withTaskGroup ở tab Máy chủ, làm mới job ngoài trang đầu

@MainActor
struct ParallelRefreshTests {
    /// Một phần lỗi (status) không làm mất phần khác (health) đã tải được.
    @Test func statusKeepsHealthWhenOnlyStatusFails() async {
        let api = ScriptedCIAPI()
        await api.failStatus(with: .transport("hết giờ"))
        let model = StatusViewModel(api: api)

        await model.load()

        #expect(model.health?.hostname == "ci-test.local")
        #expect(model.status == nil)
        #expect(model.errorMessage?.contains("hết giờ") == true)
        #expect(model.stats != nil)   // thống kê tải song song, vẫn có
    }

    /// Job chưa xong ở trang 2 được hỏi lại khi tự làm mới trang đầu.
    @Test func refreshesUnfinishedJobsBeyondFirstPage() async throws {
        let server = DemoCIServer()
        let model = JobsViewModel(api: server, pageSize: 1)
        await model.load()                              // trang 1: job 109 (đang chờ)
        let first = try #require(model.jobs.first)
        await model.loadMoreIfNeeded(after: first)      // trang 2: job 108 (đang chạy)
        #expect(model.jobs.map(\.id) == ["j-demo-109", "j-demo-108"])
        #expect(model.jobs[1].state == .running)

        _ = try await server.cancel(id: "j-demo-108")   // job 108 đổi trạng thái trên máy chủ
        await model.refreshHead()                       // chỉ tải lại trang 1…

        #expect(model.jobs.map(\.id) == ["j-demo-109", "j-demo-108"])
        #expect(model.jobs[1].state == .cancelled)      // …nhưng job 108 cũng được cập nhật
    }
}
