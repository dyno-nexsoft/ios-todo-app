import Foundation
import Testing
@testable import CIApp

// Bộ nhớ offline (Bài 15): logic thuần, bản trong bộ nhớ và ViewModel. Chạy được cả trên Windows.
// Bản SwiftData chạy cùng các bài kiểm tra `OfflineStoreContract` ở OfflineSwiftDataTests.swift (chỉ trên CI).

/// Ngày cố định để so sánh chính xác (`Date.now` mỗi lần gọi một khác).
private func day(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: 800_000_000 + minutes * 60)
}

private func makeJobs(_ count: Int, prefix: String = "j") -> [Job] {
    (0..<count).map { Job(id: "\(prefix)-\($0)", state: .succeeded) }
}

// MARK: - Khoá theo máy chủ

struct OfflineServerKeyTests {
    @Test func sameServerWithDifferentSpellingSharesKey() throws {
        let plain = try #require(URL(string: "https://ci.local:8443"))
        let slashed = try #require(URL(string: "HTTPS://CI.local:8443/"))
        #expect(OfflineServerKey.server(plain) == OfflineServerKey.server(slashed))
    }

    @Test func differentServersHaveDifferentKeys() throws {
        let first = try #require(URL(string: "https://ci.local:8443"))
        let second = try #require(URL(string: "https://ci.local:9443"))
        #expect(OfflineServerKey.server(first) != OfflineServerKey.server(second))
    }

    /// Máy chủ thật không bao giờ trùng ngăn với demo, kể cả khi tên máy là "demo".
    @Test func serverNeverCollidesWithDemo() throws {
        let url = try #require(URL(string: "http://demo"))
        #expect(OfflineServerKey.server(url) != OfflineServerKey.demo)
        #expect(OfflineServerKey.server(url).hasPrefix("server:"))
    }
}

// MARK: - Giới hạn dung lượng

struct OfflineCachePolicyTests {
    @Test func keepsJobsInOrderWithoutDuplicatesUpToLimit() {
        let jobs = makeJobs(3) + [Job(id: "j-1", state: .failed)] + makeJobs(200, prefix: "k")
        let kept = OfflineCachePolicy.jobsToKeep(jobs)
        #expect(kept.count == OfflineCachePolicy.maxJobs)
        #expect(kept.prefix(4).map(\.id) == ["j-0", "j-1", "j-2", "k-0"])
        // Job trùng giữ bản xuất hiện trước (bản mới hơn trong danh sách)
        #expect(kept[1].state == .succeeded)
        #expect(Set(kept.map(\.id)).count == kept.count)
    }

    @Test func shortLogIsKeptWhole() {
        let tail = OfflineCachePolicy.logTail("a\nb\n", maxBytes: 100)
        #expect(tail.text == "a\nb\n")
        #expect(!tail.isTruncated)
    }

    /// Log dài: giữ phần cuối, bắt đầu từ đầu một dòng.
    @Test func longLogKeepsTailFromLineStart() {
        let text = (1...100).map { "dòng \($0)" }.joined(separator: "\n")
        let tail = OfflineCachePolicy.logTail(text, maxBytes: 40)
        #expect(tail.isTruncated)
        #expect(tail.text.utf8.count <= 40)
        #expect(tail.text.hasSuffix("dòng 100"))
        #expect(tail.text.hasPrefix("dòng "))   // không có dòng cụt ở đầu
        #expect(text.hasSuffix(tail.text))
    }

    /// Không cắt giữa một ký tự nhiều byte ("ộ" là 3 byte UTF-8, emoji là 4 byte).
    @Test func neverCutsInsideCharacter() {
        let text = String(repeating: "ộ🚀", count: 50)   // một dòng duy nhất, 350 byte
        for maxBytes in 1...20 {
            let tail = OfflineCachePolicy.logTail(text, maxBytes: maxBytes)
            #expect(tail.text.utf8.count <= maxBytes)
            #expect(text.hasSuffix(tail.text))
            #expect(!tail.text.contains("\u{FFFD}"))
        }
    }

    @Test func removesOldestLogsBeyondLimit() {
        let viewedAt = ["a": day(1), "b": day(5), "c": day(3), "d": day(4)]
        #expect(OfflineCachePolicy.logsToRemove(viewedAt: viewedAt, keep: 2) == ["a", "c"])
        #expect(OfflineCachePolicy.logsToRemove(viewedAt: viewedAt, keep: 10).isEmpty)
    }

    @Test func throttlesAutomaticJobSaves() {
        #expect(OfflineCachePolicy.shouldSaveJobs(lastSavedAt: nil, now: day(0)))
        #expect(!OfflineCachePolicy.shouldSaveJobs(lastSavedAt: day(0), now: day(0.25)))
        #expect(OfflineCachePolicy.shouldSaveJobs(lastSavedAt: day(0), now: day(1)))
    }

    /// Lưu cả `Job` dạng JSON: đọc ra phải giống hệt, kể cả ngày giờ và tham số.
    @Test func codecRoundTripsJobs() throws {
        for job in DemoCIServer.sampleJobs(now: day(0)) {
            let data = try #require(OfflineCodec.data(for: job))
            #expect(OfflineCodec.job(from: data) == job)
        }
    }
}

// MARK: - Hợp đồng chung của mọi OfflineStore

/// Những điều mọi bản `OfflineStore` phải làm đúng. Bản trong bộ nhớ chạy ở đây (cả trên Windows),
/// bản SwiftData chạy cùng các hàm này ở OfflineSwiftDataTests.swift (chỉ trên CI macOS).
@MainActor
enum OfflineStoreContract {
    static let serverA = "server:https://a.local"
    static let serverB = "server:https://b.local"

    static func savesJobsInOrder(_ store: any OfflineStore) {
        #expect(store.jobs(server: serverA) == nil)
        let jobs = DemoCIServer.sampleJobs(now: day(0))
        store.saveJobs(jobs, server: serverA, at: day(1))
        #expect(store.jobs(server: serverA) == CachedJobs(jobs: jobs, savedAt: day(1)))

        // Lưu lại thì thay cả danh sách
        store.saveJobs(Array(jobs.prefix(2)), server: serverA, at: day(2))
        #expect(store.jobs(server: serverA) == CachedJobs(jobs: Array(jobs.prefix(2)), savedAt: day(2)))
    }

    static func limitsJobCount(_ store: any OfflineStore) {
        store.saveJobs(makeJobs(150), server: serverA, at: day(1))
        let saved = store.jobs(server: serverA)?.jobs ?? []
        #expect(saved.map(\.id) == makeJobs(OfflineCachePolicy.maxJobs).map(\.id))
    }

    /// Mỗi máy chủ một ngăn: không bao giờ đọc thấy job hay log của máy chủ khác.
    static func keepsServersApart(_ store: any OfflineStore) {
        store.saveJobs(makeJobs(2, prefix: "a"), server: serverA, at: day(1))
        store.saveJobs(makeJobs(3, prefix: "b"), server: serverB, at: day(1))
        store.saveLog("log của A", jobID: "a-0", server: serverA, at: day(1))

        #expect(store.jobs(server: serverA)?.jobs.map(\.id) == ["a-0", "a-1"])
        #expect(store.jobs(server: serverB)?.jobs.map(\.id) == ["b-0", "b-1", "b-2"])
        #expect(store.log(jobID: "a-0", server: serverB) == nil)
        #expect(store.jobs(server: OfflineServerKey.demo) == nil)
    }

    static func keepsNewestLogs(_ store: any OfflineStore) {
        let count = OfflineCachePolicy.maxLogs + 2
        for index in 0..<count {
            store.saveLog("log \(index)", jobID: "j-\(index)", server: serverA, at: day(Double(index)))
        }
        // Xem lại log cũ nhất: nó thành mới nhất, không bị xoá
        store.saveLog("log 0 mới", jobID: "j-0", server: serverA, at: day(Double(count)))

        #expect(store.log(jobID: "j-0", server: serverA)?.text == "log 0 mới")
        #expect(store.log(jobID: "j-1", server: serverA) == nil)
        #expect(store.log(jobID: "j-2", server: serverA) == nil)
        #expect(store.log(jobID: "j-3", server: serverA)?.text == "log 3")
        #expect(store.usage(server: serverA).logCount == OfflineCachePolicy.maxLogs)
    }

    static func keepsTailOfLongLog(_ store: any OfflineStore) {
        let text = (1...20_000).map { "line \($0)" }.joined(separator: "\n")
        store.saveLog(text, jobID: "j-1", server: serverA, at: day(1))
        let saved = store.log(jobID: "j-1", server: serverA)
        #expect(saved?.isTruncated == true)
        #expect(saved?.text.hasSuffix("line 20000") == true)
        #expect((saved?.text.utf8.count ?? .max) <= OfflineCachePolicy.maxLogBytes)
        #expect(saved?.savedAt == day(1))
    }

    static func reportsUsageAndRemovesData(_ store: any OfflineStore) {
        #expect(store.usage(server: serverA) == OfflineUsage())
        store.saveJobs(makeJobs(4, prefix: "a"), server: serverA, at: day(1))
        store.saveLog("12345", jobID: "a-0", server: serverA, at: day(1))
        store.saveJobs(makeJobs(1, prefix: "b"), server: serverB, at: day(1))

        let usage = store.usage(server: serverA)
        #expect(usage.jobCount == 4)
        #expect(usage.logCount == 1)
        #expect(usage.bytes > 5)

        // Nút "Xoá dữ liệu đã lưu": chỉ xoá máy chủ đang xem
        store.removeAll(server: serverA)
        #expect(store.usage(server: serverA) == OfflineUsage())
        #expect(store.jobs(server: serverB) != nil)

        // Đổi máy chủ: xoá hết trừ máy chủ mới; ngắt kết nối: xoá hết
        store.saveJobs(makeJobs(1, prefix: "a"), server: serverA, at: day(2))
        store.removeAll(except: serverA)
        #expect(store.jobs(server: serverA) != nil)
        #expect(store.jobs(server: serverB) == nil)
        store.removeAll(except: nil)
        #expect(store.jobs(server: serverA) == nil)
    }
}

@MainActor
struct InMemoryOfflineStoreTests {
    @Test func savesJobsInOrder() { OfflineStoreContract.savesJobsInOrder(InMemoryOfflineStore()) }
    @Test func limitsJobCount() { OfflineStoreContract.limitsJobCount(InMemoryOfflineStore()) }
    @Test func keepsServersApart() { OfflineStoreContract.keepsServersApart(InMemoryOfflineStore()) }
    @Test func keepsNewestLogs() { OfflineStoreContract.keepsNewestLogs(InMemoryOfflineStore()) }
    @Test func keepsTailOfLongLog() { OfflineStoreContract.keepsTailOfLongLog(InMemoryOfflineStore()) }
    @Test func reportsUsageAndRemovesData() { OfflineStoreContract.reportsUsageAndRemovesData(InMemoryOfflineStore()) }
}

// MARK: - ViewModel với bộ nhớ offline

@MainActor
struct OfflineViewModelTests {
    private func demoCache() -> OfflineCache {
        OfflineCache(store: InMemoryOfflineStore(), server: OfflineServerKey.demo)
    }

    @Test func savesFirstPageAfterLoading() async {
        let cache = demoCache()
        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30, cache: cache)
        await model.load()
        #expect(model.cachedAt == nil)
        #expect(cache.jobs()?.jobs == model.jobs)
    }

    /// Mở lại app khi mất mạng: hiện danh sách đã lưu, kèm lúc lưu và lỗi.
    @Test func showsCachedJobsWhenOffline() async {
        let cache = demoCache()
        let saved = Array(DemoCIServer.sampleJobs(now: day(0)).prefix(5))
        cache.saveJobs(saved, at: day(1))

        let model = JobsViewModel(api: DemoCIServer(isOffline: true), cache: cache)
        await model.load()

        #expect(model.jobs == saved)
        #expect(model.cachedAt == day(1))
        #expect(model.errorMessage != nil)
        #expect(model.hasLoaded)
        // Dữ liệu đã lưu không bị ghi đè khi tải lỗi
        #expect(cache.jobs()?.savedAt == day(1))
    }

    /// Có mạng: dữ liệu đã lưu được thay bằng bản mới từ máy chủ.
    @Test func replacesCachedJobsWithFreshOnes() async {
        let cache = demoCache()
        cache.saveJobs([Job(id: "j-old", state: .running)], at: day(1))

        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30, cache: cache)
        await model.load()

        #expect(model.cachedAt == nil)
        #expect(!model.jobs.contains { $0.id == "j-old" })
        #expect(cache.jobs()?.jobs.first?.id == model.jobs.first?.id)
        #expect(cache.jobs()?.savedAt != day(1))
    }

    /// Danh sách máy chủ đã lọc không phải toàn cảnh: không lưu. Mất mạng thì bộ lọc chạy trên
    /// bản đã lưu (bản "Tất cả"), ngay trên máy (Bài 17).
    @Test func filteredListIsNotSavedButFiltersCache() async {
        let cache = demoCache()
        let model = JobsViewModel(api: DemoCIServer(), cache: cache)
        model.filter = .failed
        await model.load()
        #expect(cache.jobs() == nil)

        let saved = [Job(id: "j-saved", state: .succeeded), Job(id: "j-saved-failed", state: .failed)]
        cache.saveJobs(saved, at: day(1))
        let offline = JobsViewModel(api: DemoCIServer(isOffline: true), cache: cache)
        offline.filter = .failed
        await offline.load()
        #expect(offline.jobs.map(\.id) == ["j-saved", "j-saved-failed"])
        #expect(offline.visibleJobs.map(\.id) == ["j-saved-failed"])
        #expect(offline.cachedAt == day(1))
    }

    @Test func savesLogAfterReading() async {
        let cache = demoCache()
        let model = LogViewModel(api: DemoCIServer(), jobID: "j-demo-106", isFinished: true, cache: cache)
        await model.follow()
        #expect(cache.log(jobID: "j-demo-106")?.text == model.buffer.text)
    }

    @Test func showsCachedLogWhenOffline() async {
        let cache = demoCache()
        cache.saveLog("bước 1\nbước 2", jobID: "j-demo-106", at: day(1))

        let model = LogViewModel(api: DemoCIServer(isOffline: true), jobID: "j-demo-106", isFinished: true, cache: cache)
        await model.follow()

        #expect(model.buffer.displayLines == ["bước 1", "bước 2"])
        #expect(model.cachedAt == day(1))
        #expect(model.errorMessage != nil)
        #expect(model.hasLoaded)
        // Không đọc được log mới thì không ghi đè bản đã lưu
        #expect(cache.log(jobID: "j-demo-106")?.savedAt == day(1))
    }

    @Test func replacesCachedLogWithFreshOne() async {
        let cache = demoCache()
        cache.saveLog("log cũ", jobID: "j-demo-106", at: day(1))

        let model = LogViewModel(api: DemoCIServer(), jobID: "j-demo-106", isFinished: true, cache: cache)
        await model.follow()

        #expect(model.cachedAt == nil)
        #expect(!model.buffer.lines.contains("log cũ"))
        #expect(model.buffer.lines.last == "✅ Succeeded")
    }

    /// Máy chủ giả lập ở chế độ mất mạng ném cùng loại lỗi với `HTTPCIClient`.
    @Test func offlineDemoServerThrowsTransportError() async {
        await #expect(throws: CIError.self) {
            _ = try await DemoCIServer(isOffline: true).jobs(state: nil, before: nil, limit: 30)
        }
    }
}
