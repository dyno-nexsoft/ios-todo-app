import Foundation
import Testing
@testable import CIModels

// Bài 27: nút "Đã xem" trên widget tương tác. Quyết định hiện gì và kho App Group là logic thuần,
// nên chạy được cả bằng `swift test` trên Windows. Phần WidgetKit/AppIntents chỉ kiểm được trên CI macOS.

struct SeenFailureStatusTests {
    private let failure = JobSummary.Failure(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: "2 tests failed")
    private let now = Date(timeIntervalSince1970: 1_800_006_060)

    private func summary(failure: JobSummary.Failure?) -> JobSummary {
        JobSummary(running: 1, queued: 1, latestFailure: failure, updatedAt: now)
    }

    /// Chưa có bản tóm tắt (chưa mở app, hoặc không có App Group): không có gì để bấm.
    @Test func noSummaryMeansNoFailure() {
        let status = SeenFailureStatus(summary: nil, seenFailureID: "j-demo-107")
        #expect(status == .noFailure)
        #expect(!status.showsSeenButton)
    }

    @Test func noFailureInSummary() {
        let status = SeenFailureStatus(summary: summary(failure: nil), seenFailureID: nil)
        #expect(status == .noFailure)
        #expect(!status.showsSeenButton)
    }

    /// Chưa bấm "Đã xem" lần nào: job lỗi hiện đỏ, có nút.
    @Test func unseenFailureShowsButton() {
        let status = SeenFailureStatus(summary: summary(failure: failure), seenFailureID: nil)
        #expect(status == .new(failure))
        #expect(status.showsSeenButton)
    }

    @Test func seenFailureHidesButton() {
        let status = SeenFailureStatus(summary: summary(failure: failure), seenFailureID: "j-demo-107")
        #expect(status == .seen(failure))
        #expect(!status.showsSeenButton)
    }

    /// Đã xem job lỗi cũ, rồi có job lỗi MỚI: lại hiện đỏ, có nút (id cũ tự hết tác dụng).
    @Test func newerFailureIsNewAgain() {
        let newer = JobSummary.Failure(id: "j-demo-112", runNumber: 112, title: "xcode.build", message: nil)
        let status = SeenFailureStatus(summary: summary(failure: newer), seenFailureID: "j-demo-107")
        #expect(status == .new(newer))
        #expect(status.showsSeenButton)
    }
}

struct SeenFailureStoreTests {
    /// Mỗi test một kho UserDefaults riêng, không đụng App Group thật.
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "test-seen-failure-\(UUID().uuidString)"))
    }

    @Test func emptyAtFirst() throws {
        let store = try SeenFailureStore(defaults: makeDefaults())
        #expect(store.load() == nil)
    }

    @Test func remembersLatestSeenID() throws {
        let store = try SeenFailureStore(defaults: makeDefaults())

        #expect(store.markSeen("j-demo-107"))
        #expect(store.load() == "j-demo-107")

        // Chỉ giữ một id: id mới thay id cũ
        #expect(store.markSeen("j-demo-112"))
        #expect(store.load() == "j-demo-112")
    }

    @Test func ignoresEmptyID() throws {
        let store = try SeenFailureStore(defaults: makeDefaults())
        store.markSeen("j-demo-107")

        #expect(!store.markSeen(""))
        #expect(store.load() == "j-demo-107")
    }

    @Test func clearForgetsID() throws {
        let store = try SeenFailureStore(defaults: makeDefaults())
        store.markSeen("j-demo-107")

        store.clear()

        #expect(store.load() == nil)
    }

    /// Widget ghi khoá riêng, app ghi bản tóm tắt: cùng một kho App Group mà không ghi đè nhau.
    @Test func doesNotTouchJobSummary() throws {
        let defaults = try makeDefaults()
        let summaries = JobSummaryStore(defaults: defaults)
        let seen = SeenFailureStore(defaults: defaults)
        let failure = JobSummary.Failure(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: nil)
        let summary = JobSummary(running: 0, queued: 0, latestFailure: failure, updatedAt: Date(timeIntervalSince1970: 0))
        summaries.save(summary)

        seen.markSeen("j-demo-107")
        seen.clear()

        #expect(SeenFailureStore.key != JobSummaryStore.key)
        #expect(summaries.load() == summary)
    }

    /// Đường đi của nút: widget đọc bản tóm tắt và id đã xem từ CÙNG kho, ra đúng trạng thái.
    @Test func statusFromSharedStore() throws {
        let defaults = try makeDefaults()
        let failure = JobSummary.Failure(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: nil)
        JobSummaryStore(defaults: defaults)
            .save(JobSummary(running: 0, queued: 0, latestFailure: failure, updatedAt: Date(timeIntervalSince1970: 0)))
        let seen = SeenFailureStore(defaults: defaults)

        func status() -> SeenFailureStatus {
            SeenFailureStatus(summary: JobSummaryStore(defaults: defaults).load(), seenFailureID: seen.load())
        }

        #expect(status() == .new(failure))
        seen.markSeen(failure.id)   // việc MarkFailureSeenIntent làm khi bấm nút
        #expect(status() == .seen(failure))
    }
}
