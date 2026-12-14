import Foundation
import Observation

/// ViewModel của danh sách job (MVVM): giữ dữ liệu và logic tải trang, View chỉ việc hiển thị.
///
/// Nhận `any CIAPI` qua init (Dependency Injection), nên unit test truyền máy chủ giả vào được.
@MainActor
@Observable
final class JobsViewModel {
    /// Bộ lọc trạng thái. `nil` = tất cả.
    var filter: JobState? {
        didSet {
            // Đổi bộ lọc → xoá danh sách cũ, tải lại từ đầu
            guard filter != oldValue else { return }
            jobs = []
            nextCursor = nil
            Task { await load() }
        }
    }

    private(set) var jobs: [Job] = []
    private(set) var nextCursor: String?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    /// Đã tải xong ít nhất một lần (để phân biệt "đang tải lần đầu" với "danh sách rỗng").
    private(set) var hasLoaded = false

    let pageSize: Int
    private let api: any CIAPI
    /// Nhận bản tóm tắt cho widget mỗi lần tải xong (Bài 11). `nil` = không gửi (unit test cũ, Preview).
    private let summaryPublisher: (any JobSummaryPublishing)?

    init(api: any CIAPI, pageSize: Int = AppConfig.jobPageSize, summaryPublisher: (any JobSummaryPublishing)? = nil) {
        self.api = api
        self.pageSize = pageSize
        self.summaryPublisher = summaryPublisher
    }

    /// Các lựa chọn của bộ lọc, theo thứ tự hiển thị.
    static let filterOptions: [JobState?] = [nil, .running, .queued, .failed, .succeeded, .cancelled]

    /// Tải trang đầu, thay toàn bộ danh sách (lần đầu, kéo để làm mới).
    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.jobs(state: filter, before: nil, limit: pageSize)
            jobs = page.jobs
            nextCursor = page.nextCursor
            errorMessage = nil
            publishSummary(of: page.jobs)
        } catch {
            errorMessage = describe(error)
        }
        hasLoaded = true
    }

    /// Tự làm mới định kỳ: tải trang đầu rồi GỘP vào danh sách, không mất các trang đã cuộn tới.
    func refreshHead() async {
        guard !isLoading, !isLoadingMore else { return }
        do {
            let page = try await api.jobs(state: filter, before: nil, limit: pageSize)
            let merged = JobList.merge(head: page.jobs, into: jobs)
            if jobs != merged.jobs { jobs = merged.jobs }   // không đổi thì không vẽ lại
            if !merged.keptTail { nextCursor = page.nextCursor }
            errorMessage = nil
            publishSummary(of: page.jobs)
        } catch {
            // Lỗi khi tự làm mới: giữ dữ liệu cũ, chỉ hiện thông báo
            errorMessage = describe(error)
        }
    }

    /// Cuộn tới gần cuối danh sách thì tải trang tiếp theo ("cuộn vô hạn").
    func loadMoreIfNeeded(after job: Job) async {
        guard let cursor = nextCursor, !isLoadingMore,
              let index = jobs.firstIndex(where: { $0.id == job.id }), index >= jobs.count - 5
        else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await api.jobs(state: filter, before: cursor, limit: pageSize)
            jobs = JobList.appendPage(page.jobs, to: jobs)
            nextCursor = page.nextCursor
        } catch {
            errorMessage = describe(error)
        }
    }

    /// Gửi bản tóm tắt trang đầu cho widget. Đang lọc (ví dụ chỉ job lỗi) thì trang đầu không
    /// phản ánh đúng cả máy chủ, nên bỏ qua.
    private func publishSummary(of page: [Job]) {
        guard filter == nil else { return }
        summaryPublisher?.publish(JobSummary(jobs: page, now: .now))
    }
}
