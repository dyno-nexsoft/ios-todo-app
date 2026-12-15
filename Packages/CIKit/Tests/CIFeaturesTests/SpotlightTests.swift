import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking

// Bài 23: đổi Job thành nội dung tìm kiếm của Spotlight. Logic thuần, chạy được trên Windows.
// Phần Core Spotlight (NSUserActivity) thử ở SpotlightActivityTests, chỉ chạy trên CI macOS.

struct JobSpotlightEntryTests {
    private let failedTest = Job(
        id: "j-demo-107", state: .failed, command: "ci_scripts/test.sh", actionName: "xcode.test",
        actionParams: ["branch": .string("feature/sync"), "platform": .string("iPhone")],
        createdBy: "taylor", lastLine: "❌ Failed", runNumber: 107, machine: "runner-2",
        failure: "2 tests failed"
    )

    @Test func titleDescriptionAndKeywords() {
        let entry = JobSpotlight.entry(for: failedTest, displayName: "Chạy test", stateTitle: "Lỗi")
        #expect(entry.jobID == "j-demo-107")
        #expect(entry.title == "#107 · Chạy test")
        #expect(entry.contentDescription == "Lỗi · feature/sync")
        #expect(entry.keywords == ["j-demo-107", "xcode.test", "Chạy test", "#107", "107", "Lỗi", "feature/sync"])
    }

    /// Không có tên dễ đọc, số job, nhánh: dùng tên action, bỏ phần thiếu, không có dấu "·" thừa.
    @Test func fallsBackToActionName() {
        let job = Job(id: "j-1", state: .running, actionName: "custom.deploy")
        let entry = JobSpotlight.entry(for: job, displayName: nil, stateTitle: "Đang chạy")
        #expect(entry.title == "custom.deploy")
        #expect(entry.contentDescription == "Đang chạy")
        #expect(entry.keywords == ["j-1", "custom.deploy", "Đang chạy"])
    }

    /// Chỉ mục hiện ra cho bất kỳ ai cầm máy: không có địa chỉ máy chủ, người tạo, máy build, lệnh.
    @Test func containsOnlyJobSummary() {
        let entry = JobSpotlight.entry(for: failedTest, displayName: "Chạy test", stateTitle: "Lỗi")
        let text = ([entry.title, entry.contentDescription, entry.uniqueIdentifier] + entry.keywords).joined(separator: "\n")
        for secret in ["taylor", "runner-2", "ci_scripts", "http", ".local", "2 tests failed"] {
            #expect(!text.contains(secret), "Chỉ mục chứa \(secret)")
        }
    }

    @Test func identifierIsJobDeepLink() {
        let id = JobSpotlight.uniqueIdentifier(forJobID: "j-demo-107")
        #expect(id == "ciapp://job/j-demo-107")
        #expect(JobSpotlight.deepLink(forIdentifier: id) == .job(id: "j-demo-107"))
    }

    /// Chỉ mở job: id lạ hay link tới tab/màn Kết nối thì bỏ qua.
    @Test func rejectsOtherIdentifiers() {
        #expect(JobSpotlight.deepLink(forIdentifier: "ciapp://settings") == nil)
        #expect(JobSpotlight.deepLink(forIdentifier: "ciapp://connect?server=ci.local") == nil)
        #expect(JobSpotlight.deepLink(forIdentifier: "j-demo-107") == nil)
        #expect(JobSpotlight.deepLink(forIdentifier: "") == nil)
    }

    @Test func changedEntriesSkipsUnchanged() {
        let running = JobSpotlight.entry(for: Job(id: "a", state: .running), displayName: nil, stateTitle: "Đang chạy")
        let done = JobSpotlight.entry(for: Job(id: "a", state: .succeeded), displayName: nil, stateTitle: "Thành công")
        let other = JobSpotlight.entry(for: Job(id: "b", state: .failed), displayName: nil, stateTitle: "Lỗi")

        #expect(JobSpotlight.changedEntries([running, other], indexed: ["a": running, "b": other]).isEmpty)
        #expect(JobSpotlight.changedEntries([done, other], indexed: ["a": running, "b": other]) == [done])
        #expect(JobSpotlight.changedEntries([other], indexed: [:]) == [other])
    }
}

/// Ghi lại các lần ghi chỉ mục thay cho Core Spotlight.
@MainActor
private final class RecordingSpotlightIndex: JobSpotlightIndexing {
    private(set) var batches: [[JobSpotlightEntry]] = []
    private(set) var removals = 0

    func index(_ entries: [JobSpotlightEntry]) {
        batches.append(entries)
    }

    func removeAll() {
        removals += 1
    }
}

@MainActor
struct JobSpotlightIndexerTests {
    @Test func indexesOnlyNewOrChangedJobs() {
        let index = RecordingSpotlightIndex()
        let indexer = JobSpotlightIndexer(index: index, displayName: { _ in nil }, stateTitle: { $0.rawValue })

        indexer.update(with: [Job(id: "a", state: .running), Job(id: "b", state: .failed)])
        indexer.update(with: [Job(id: "a", state: .running), Job(id: "b", state: .failed)])
        indexer.update(with: [Job(id: "a", state: .succeeded), Job(id: "b", state: .failed)])
        indexer.update(with: [])

        #expect(index.batches.map { $0.map(\.jobID) } == [["a", "b"], ["a"]])
        #expect(index.batches.last?.first?.contentDescription == "succeeded")
        #expect(index.removals == 0)   // job trôi khỏi danh sách vẫn giữ trong chỉ mục
    }

    /// Danh sách job tải xong thì vào chỉ mục; tự làm mới không đổi gì thì không ghi lại.
    @Test func jobsViewModelIndexesLoadedJobs() async throws {
        let index = RecordingSpotlightIndex()
        let model = JobsViewModel(
            api: DemoCIServer(),
            displayName: { $0.actionName == "xcode.test" ? "Chạy test" : nil },
            spotlight: JobSpotlightIndexer(index: index, displayName: { $0.actionName == "xcode.test" ? "Chạy test" : nil },
                                           stateTitle: { $0.rawValue })
        )

        await model.load()
        let entries = try #require(index.batches.first)
        #expect(entries.count == model.jobs.count)
        #expect(entries.contains { $0.title == "#107 · Chạy test" })

        await model.refreshHead()
        #expect(index.batches.count == 1)
    }
}
