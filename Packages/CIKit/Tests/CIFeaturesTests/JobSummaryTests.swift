import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bản tóm tắt job cho widget (Bài 11): mã hoá, khi nào ghi lại, kho App Group. Logic thuần.

struct JobSummaryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func summarizesDemoJobs() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        #expect(summary.running == 1)   // j-demo-108
        #expect(summary.queued == 1)    // j-demo-109
        #expect(summary.updatedAt == now)

        // Lỗi gần nhất là job MỚI NHẤT có trạng thái lỗi (107), không phải 102
        let failure = try #require(summary.latestFailure)
        #expect(failure.id == "j-demo-107")
        #expect(failure.label == "#107")
        #expect(failure.title == "xcode.test")
        // Emoji đầu câu đã được bỏ (icon trên widget nói lên điều đó)
        #expect(failure.message?.hasPrefix("2 tests failed") == true)
    }

    @Test func noFailureWhenNothingFailed() {
        let summary = JobSummary(jobs: [Job(id: "a", state: .succeeded), Job(id: "b", state: .running)], now: now)
        #expect(summary.latestFailure == nil)
        #expect(summary.running == 1)
        #expect(summary.queued == 0)
    }

    @Test func failureWithoutRunNumberUsesID() {
        let summary = JobSummary(jobs: [Job(id: "j-1", state: .failed, lastLine: "❌ Failed (exit 1)")], now: now)
        #expect(summary.latestFailure?.label == "j-1")
        #expect(summary.latestFailure?.message == "Failed (exit 1)")
    }

    // MARK: Chọn deep link

    @Test func linkOpensLatestFailedJob() {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        #expect(JobSummary.link(for: summary) == .job(id: "j-demo-107"))
        #expect(JobSummary.link(for: summary).url.absoluteString == "ciapp://job/j-demo-107")
    }

    @Test func linkOpensJobsTabWithoutFailure() {
        let summary = JobSummary(running: 2, queued: 0, latestFailure: nil, updatedAt: now)
        #expect(JobSummary.link(for: summary) == .tab(.jobs))
        // Chưa có dữ liệu cũng mở tab Job
        #expect(JobSummary.link(for: nil).url.absoluteString == "ciapp://jobs")
    }

    // MARK: Mã hoá

    @Test func roundTripsThroughJSON() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        let decoded = try JobSummary.decoded(from: summary.encoded())
        #expect(decoded == summary)
    }

    /// Dữ liệu hỏng (hoặc của phiên bản khác) thì coi như chưa có, không crash.
    @Test func invalidDataDecodesToNil() {
        #expect(JobSummary.decoded(from: Data("không phải JSON".utf8)) == nil)
        #expect(JobSummary.decoded(from: Data(#"{"running": 1}"#.utf8)) == nil)
    }

    // MARK: Khi nào ghi lại

    @Test func replacesOnlyWhenContentChangesOrIsOld() {
        let old = JobSummary(running: 1, queued: 0, latestFailure: nil, updatedAt: now)
        var same = old
        same.updatedAt = now.addingTimeInterval(5)
        var changed = same
        changed.running = 2
        var stale = old
        stale.updatedAt = now.addingTimeInterval(JobSummary.refreshInterval)

        #expect(old.shouldReplace(nil))
        #expect(!same.shouldReplace(old))
        #expect(changed.shouldReplace(old))
        #expect(stale.shouldReplace(old))
    }
}

struct JobSummaryStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Mỗi test một kho UserDefaults riêng, không đụng App Group thật.
    private func makeStore() throws -> JobSummaryStore {
        let defaults = try #require(UserDefaults(suiteName: "test-\(UUID().uuidString)"))
        return JobSummaryStore(defaults: defaults)
    }

    @Test func emptyStoreHasNoSummary() throws {
        #expect(try makeStore().load() == nil)
    }

    @Test func savesAndLoads() throws {
        let store = try makeStore()
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        #expect(store.save(summary))
        #expect(store.load() == summary)

        store.clear()
        #expect(store.load() == nil)
    }

    /// Lưu cùng số liệu liên tục (app tải lại mỗi 5 giây) thì chỉ ghi lần đầu.
    @Test func skipsUnchangedSummary() throws {
        let store = try makeStore()
        let first = JobSummary(running: 1, queued: 1, latestFailure: nil, updatedAt: now)
        var again = first
        again.updatedAt = now.addingTimeInterval(5)

        #expect(store.save(first))
        #expect(!store.save(again))
        #expect(store.load()?.updatedAt == now)
    }

    /// Tên App Group phải khớp entitlements (Config/*.entitlements) và có tiền tố "group.".
    @Test func appGroupNameIsStable() {
        #expect(JobSummaryStore.appGroupID == "group." + AppIdentifiers.app)
    }
}
