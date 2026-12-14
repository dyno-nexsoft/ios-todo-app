import Foundation
import Observation

/// ViewModel của danh sách job (MVVM): giữ dữ liệu và logic tải trang, View chỉ việc hiển thị.
///
/// Nhận `any CIAPI` qua init (Dependency Injection), nên unit test truyền máy chủ giả vào được.
///
/// Có bộ nhớ offline (Bài 15) thì làm theo kiểu "stale-while-revalidate": hiện ngay danh sách đã lưu,
/// rồi mới tải mới từ máy chủ. Mất mạng thì vẫn xem được danh sách đã lưu.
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
            cachedAt = nil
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
    /// Khác `nil`: danh sách đang hiện là dữ liệu đã lưu lúc này, chưa tải được bản mới từ máy chủ.
    private(set) var cachedAt: Date?

    let pageSize: Int
    private let api: any CIAPI
    /// Nhận bản tóm tắt cho widget mỗi lần tải xong (Bài 11). `nil` = không gửi (unit test cũ, Preview).
    private let summaryPublisher: (any JobSummaryPublishing)?
    /// Bộ nhớ offline của máy chủ đang kết nối (Bài 15). `nil` = không lưu (unit test cũ, Preview).
    private let cache: OfflineCache?
    /// Lần cuối ghi danh sách xuống máy, để tự làm mới mỗi 5 giây không ghi liên tục.
    private var lastSavedAt: Date?

    init(
        api: any CIAPI,
        pageSize: Int = AppConfig.jobPageSize,
        summaryPublisher: (any JobSummaryPublishing)? = nil,
        cache: OfflineCache? = nil
    ) {
        self.api = api
        self.pageSize = pageSize
        self.summaryPublisher = summaryPublisher
        self.cache = cache
    }

    /// Các lựa chọn của bộ lọc, theo thứ tự hiển thị.
    static let filterOptions: [JobState?] = [nil, .running, .queued, .failed, .succeeded, .cancelled]

    /// Tải trang đầu, thay toàn bộ danh sách (lần đầu, kéo để làm mới).
    func load() async {
        showCachedJobsIfEmpty()
        isLoading = true
        defer { isLoading = false }
        do {
            let page = try await api.jobs(state: filter, before: nil, limit: pageSize)
            jobs = page.jobs
            nextCursor = page.nextCursor
            errorMessage = nil
            cachedAt = nil
            publishSummary(of: page.jobs)
            saveToCache(force: true)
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
            if cachedAt != nil {
                // Đang hiện dữ liệu đã lưu (lần tải đầu bị lỗi): thay hẳn bằng bản mới, không gộp,
                // vì phần đuôi đã lưu có thể đã cũ và không có con trỏ để tải trang tiếp.
                jobs = page.jobs
                nextCursor = page.nextCursor
                cachedAt = nil
                saveToCache(force: true)
            } else {
                let merged = JobList.merge(head: page.jobs, into: jobs)
                if jobs != merged.jobs {   // không đổi thì không vẽ lại, không ghi lại
                    jobs = merged.jobs
                    saveToCache(force: false)
                }
                if !merged.keptTail { nextCursor = page.nextCursor }
            }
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
            saveToCache(force: true)
        } catch {
            errorMessage = describe(error)
        }
    }

    // MARK: - Bộ nhớ offline

    /// Mở màn hình lần đầu (hoặc vừa bỏ bộ lọc): hiện ngay danh sách đã lưu trong lúc chờ máy chủ.
    /// Danh sách lọc thì không lưu (chỉ lưu "Tất cả"), nên cũng không hiện.
    private func showCachedJobsIfEmpty() {
        guard filter == nil, jobs.isEmpty, let cached = cache?.jobs(), !cached.jobs.isEmpty else { return }
        jobs = cached.jobs
        nextCursor = nil   // trang sau chỉ tải được khi đã có dữ liệu mới từ máy chủ
        cachedAt = cached.savedAt
    }

    /// Ghi danh sách đang hiện xuống máy. `force == false` (tự làm mới) thì cách lần ghi trước
    /// ít nhất `OfflineCachePolicy.minimumJobSaveInterval`.
    private func saveToCache(force: Bool) {
        guard filter == nil, let cache else { return }
        let now = Date.now
        guard force || OfflineCachePolicy.shouldSaveJobs(lastSavedAt: lastSavedAt, now: now) else { return }
        cache.saveJobs(jobs, at: now)
        lastSavedAt = now
    }

    /// Gửi bản tóm tắt trang đầu cho widget. Đang lọc (ví dụ chỉ job lỗi) thì trang đầu không
    /// phản ánh đúng cả máy chủ, nên bỏ qua.
    private func publishSummary(of page: [Job]) {
        guard filter == nil else { return }
        summaryPublisher?.publish(JobSummary(jobs: page, now: .now))
    }
}
