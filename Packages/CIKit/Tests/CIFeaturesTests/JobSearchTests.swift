import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking

// Tìm kiếm, lọc job và xuất log (Bài 17): logic thuần, chạy được cả trên Windows (`swift test`).

/// Tên dễ đọc giống trên màn hình tiếng Việt (bản thật dịch bằng `LocalizedStringResource`,
/// xem `Job.displayName` trong JobComponents.swift).
private func vietnameseName(_ job: Job) -> String? {
    switch job.actionName {
    case "xcode.test": "Chạy test"
    case "xcode.build": "Build ứng dụng"
    case "xcode.archive": "Đóng gói bản phát hành"
    default: nil
    }
}

private let demoJobs = DemoCIServer.sampleJobs(now: Date(timeIntervalSinceReferenceDate: 800_000_000))
/// Job lỗi trong dữ liệu mẫu, mới nhất trước: #107, #102 và các job "Chạy test" cũ bị lỗi mà
/// Bài 16 thêm vào cho biểu đồ thống kê (#98, #92… #62).
private let failedTestIDs = [98, 92, 86, 80, 74, 68, 62].map { "j-demo-\($0)" }

private func ids(_ jobs: [Job]) -> [String] { jobs.map(\.id) }

// MARK: - Chuẩn hoá chữ

struct JobSearchNormalizeTests {
    @Test(arguments: [
        ("Chạy TEST", "chay test"),
        ("Đóng gói bản phát hành", "dong goi ban phat hanh"),
        ("ĐỔI NHÁNH", "doi nhanh"),
        ("feature/sync", "feature/sync"),
    ])
    func removesCaseAndVietnameseMarks(input: String, expected: String) {
        #expect(JobSearch.normalize(input) == expected)
    }

    @Test func splitsQueryIntoTerms() {
        #expect(JobSearch.terms(of: "  Chạy   TEST ") == ["chay", "test"])
        #expect(JobSearch.terms(of: "   ").isEmpty)
        #expect(JobSearch.terms(of: "").isEmpty)
    }
}

// MARK: - Lọc

struct JobSearchFilterTests {
    @Test func emptyQueryKeepsEverythingInOrder() {
        #expect(JobSearch.filter(demoJobs, query: "", state: nil) == demoJobs)
        #expect(JobSearch.filter(demoJobs, query: "  \n ", state: nil) == demoJobs)
    }

    @Test func emptyQueryWithStateKeepsOnlyThatState() {
        let failed = JobSearch.filter(demoJobs, query: "", state: .failed)
        #expect(ids(failed) == ["j-demo-107", "j-demo-102"] + failedTestIDs)
    }

    /// Gõ không dấu vẫn tìm được tên có dấu đang hiện trên màn hình.
    @Test func queryWithoutMarksMatchesVietnameseName() {
        let found = JobSearch.filter(demoJobs, query: "dong goi", state: nil, displayName: vietnameseName)
        #expect(ids(found) == ["j-demo-106"])
    }

    /// Gõ có dấu, chữ hoa: kết quả giống hệt gõ không dấu.
    @Test func queryWithMarksAndCapitalsMatchesTheSame() {
        let plain = JobSearch.filter(demoJobs, query: "chay test", state: nil, displayName: vietnameseName)
        let marked = JobSearch.filter(demoJobs, query: "CHẠY Test", state: nil, displayName: vietnameseName)
        #expect(!plain.isEmpty)
        #expect(plain == marked)
        #expect(plain.allSatisfy { $0.actionName == "xcode.test" })
    }

    /// Không có tên dễ đọc (tên dịch) thì vẫn tìm theo tên action gốc.
    @Test func matchesActionNameWithoutDisplayName() {
        let found = JobSearch.filter(demoJobs, query: "xcode.archive", state: nil)
        #expect(ids(found) == ["j-demo-106"])
        #expect(JobSearch.filter(demoJobs, query: "dong goi", state: nil).isEmpty)
    }

    @Test(arguments: ["107", "#107", "j-demo-107", "J-DEMO-107"])
    func matchesJobNumberAndID(query: String) {
        #expect(ids(JobSearch.filter(demoJobs, query: query, state: nil)) == ["j-demo-107"])
    }

    @Test func matchesBranch() {
        #expect(ids(JobSearch.filter(demoJobs, query: "feature/sync", state: nil)) == ["j-demo-107"])
        #expect(ids(JobSearch.filter(demoJobs, query: "sync", state: nil)) == ["j-demo-107"])
    }

    @Test func matchesCommitParameter() {
        let job = Job(id: "j-1", state: .succeeded, actionName: "xcode.build",
                      actionParams: ["commit": .string("3f2a9c1")])
        #expect(JobSearch.filter([job], query: "3F2A", state: nil) == [job])
    }

    /// Nhiều từ: job phải chứa đủ các từ (ở trường nào cũng được).
    @Test func everyTermMustMatch() {
        let found = JobSearch.filter(demoJobs, query: "test feature", state: nil)
        #expect(ids(found) == ["j-demo-109", "j-demo-107"])
        #expect(JobSearch.filter(demoJobs, query: "test feature/widgets", state: nil).isEmpty)
    }

    /// Chữ VÀ trạng thái: "feature" có 3 job (đang chờ, lỗi, đã huỷ), chỉ một job lỗi.
    @Test func combinesQueryWithState() {
        #expect(ids(JobSearch.filter(demoJobs, query: "feature", state: nil))
            == ["j-demo-109", "j-demo-107", "j-demo-104"])
        #expect(ids(JobSearch.filter(demoJobs, query: "feature", state: .failed)) == ["j-demo-107"])
        #expect(JobSearch.filter(demoJobs, query: "feature", state: .succeeded).isEmpty)
    }

    @Test func unknownTextFindsNothing() {
        #expect(JobSearch.filter(demoJobs, query: "khong-co-job-nay", state: nil).isEmpty)
    }

    /// Không tìm trong các trường khác (người tạo, dòng log cuối): chỉ tên, số, mã, nhánh/commit.
    @Test func doesNotSearchOtherFields() {
        #expect(JobSearch.filter(demoJobs, query: "taylor", state: nil).isEmpty)
        #expect(JobSearch.filter(demoJobs, query: "Apple Watch", state: nil).isEmpty)
    }
}

// MARK: - ViewModel

@MainActor
struct JobSearchViewModelTests {
    @Test func searchTextFiltersLoadedJobsWithoutReloading() async {
        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30, displayName: vietnameseName)
        await model.load()
        #expect(!model.isSearching)
        #expect(model.visibleJobs == model.jobs)

        model.searchText = "  "
        #expect(!model.isSearching)
        #expect(model.visibleJobs.count == 30)

        model.searchText = "dong goi"
        #expect(model.isSearching)
        #expect(ids(model.visibleJobs) == ["j-demo-106"])
        #expect(model.jobs.count == 30)   // danh sách đã tải giữ nguyên
    }

    /// Đổi bộ lọc: thấy kết quả ngay trên danh sách đã tải, rồi máy chủ trả danh sách đầy đủ.
    @Test func filterAppliesImmediatelyThenReloads() async {
        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30)
        await model.load()

        model.filter = .failed
        // Trang đầu (30 job) là #109 tới #80
        #expect(ids(model.visibleJobs) == ["j-demo-107", "j-demo-102"] + failedTestIDs.prefix(4))

        await model.load()
        #expect(model.jobs.allSatisfy { $0.state == .failed })
        #expect(model.visibleJobs == model.jobs)
    }

    /// Mất mạng: bộ lọc và ô tìm kiếm vẫn chạy trên danh sách đã lưu (Bài 15).
    @Test func filtersCachedJobsWhenOffline() async {
        let cache = OfflineCache(store: InMemoryOfflineStore(), server: OfflineServerKey.demo)
        cache.saveJobs(demoJobs, at: .now)
        let model = JobsViewModel(api: DemoCIServer(isOffline: true), cache: cache, displayName: vietnameseName)
        await model.load()
        #expect(model.cachedAt != nil)
        #expect(model.errorMessage != nil)

        model.searchText = "chay test"
        model.filter = .failed
        #expect(ids(model.visibleJobs) == ["j-demo-107"] + failedTestIDs)

        await model.load()   // vẫn mất mạng: giữ danh sách đã lưu, không xoá
        #expect(ids(model.visibleJobs) == ["j-demo-107"] + failedTestIDs)
    }

    /// Đang lọc theo máy chủ (chỉ job lỗi) rồi bỏ lọc: không lọc tiếp trên danh sách thiếu,
    /// mà tải lại danh sách đầy đủ.
    @Test func clearingServerFilterReloadsFullList() async {
        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30)
        model.filter = .failed
        await model.load()
        #expect(model.jobs.allSatisfy { $0.state == .failed })

        model.filter = nil
        #expect(model.jobs.isEmpty)   // danh sách chỉ có job lỗi bị bỏ, không hiện nhầm là "Tất cả"
        await model.load()
        #expect(model.jobs.count == 30)
    }
}

// MARK: - Xuất log

struct LogExportTests {
    @Test func fileNameHasJobNumber() {
        let export = LogExport(jobID: "j-demo-107", runNumber: 107, text: "a")
        #expect(export.fileName == "log-job-107.txt")
    }

    @Test func fileNameFallsBackToSafeJobID() {
        #expect(LogExport(jobID: "j-demo-107", runNumber: nil, text: "").fileName == "log-j-demo-107.txt")
        #expect(LogExport(jobID: "a/b:c d", runNumber: nil, text: "").fileName == "log-a-b-c-d.txt")
        #expect(LogExport(jobID: "", runNumber: nil, text: "").fileName == "log-job.txt")
    }

    /// Nội dung file là log nguyên văn (có tiếng Việt, emoji), kết thúc bằng một dấu xuống dòng.
    @Test func contentIsLogTextWithFinalNewline() {
        let text = "▶ Bắt đầu\n✖ testMergeKeepsNewest lỗi\n❌ Failed (exit 65)"
        let export = LogExport(jobID: "j-demo-107", runNumber: 107, text: text)
        #expect(export.content == text + "\n")
        #expect(String(decoding: export.data, as: UTF8.self) == text + "\n")

        let ended = LogExport(jobID: "j", runNumber: 1, text: "xong\n")
        #expect(ended.content == "xong\n")
        #expect(LogExport(jobID: "j", runNumber: 1, text: "").data.isEmpty)
    }

    /// Xuất từ log thật của màn hình: đúng các dòng đang hiện (đã bỏ mã màu ANSI).
    @Test func exportsDisplayedLog() {
        var buffer = LogBuffer()
        buffer.append(Data("\u{1B}[32m✔ No issues\u{1B}[0m\nđang chạy".utf8))
        let export = LogExport(jobID: "j-demo-108", runNumber: 108, text: buffer.text)
        #expect(export.content == "✔ No issues\nđang chạy\n")
    }
}
