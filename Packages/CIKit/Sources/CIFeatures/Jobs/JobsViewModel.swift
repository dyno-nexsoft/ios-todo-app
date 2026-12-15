import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

/// ViewModel của danh sách job (MVVM): giữ dữ liệu và logic tải trang, View chỉ việc hiển thị.
///
/// Nhận `any CIAPI` qua init (Dependency Injection), nên unit test truyền máy chủ giả vào được.
///
/// Có bộ nhớ offline (Bài 15) thì làm theo kiểu "stale-while-revalidate": hiện ngay danh sách đã lưu,
/// rồi mới tải mới từ máy chủ. Mất mạng thì vẫn xem được danh sách đã lưu.
///
/// Tìm kiếm và bộ lọc trạng thái (Bài 17) lọc ngay trên danh sách đã tải (`visibleJobs`),
/// nên có kết quả tức thì và dùng được cả khi mất mạng.
///
/// Cập nhật trực tiếp (Bài 32): `keepUpdated` nghe luồng trạng thái máy chủ (`job_upsert`, `job_removed`)
/// để job đổi trạng thái hiện ngay, và vẫn tự tải lại định kỳ để dự phòng (thưa hơn khi luồng đang chạy).
@MainActor
@Observable
public final class JobsViewModel {
    /// Bộ lọc trạng thái. `nil` = tất cả.
    ///
    /// Đổi bộ lọc thì làm hai việc (Bài 17):
    /// 1. Lọc NGAY trên danh sách đã tải (`visibleJobs`): thấy kết quả tức thì, cả khi mất mạng.
    /// 2. Hỏi lại máy chủ danh sách đúng trạng thái đó, để thấy cả job cũ chưa tải tới.
    public var filter: JobState? {
        didSet {
            guard filter != oldValue else { return }
            if loadedFilter != nil {
                // Danh sách đang có là máy chủ đã lọc theo bộ lọc CŨ (ví dụ chỉ job lỗi): lọc tiếp
                // trên máy không ra đủ job của bộ lọc mới, nên bỏ đi và tải lại từ đầu.
                jobs = []
                cachedAt = nil
            }
            // Danh sách đầy đủ ("Tất cả", hoặc bản đã lưu) thì giữ lại để `visibleJobs` lọc ngay.
            // Con trỏ trang sau thuộc câu hỏi cũ gửi máy chủ, nên bỏ: tải xong mới có con trỏ mới.
            nextCursor = nil
            Task { await load() }
        }
    }

    /// Chữ trong ô tìm kiếm (Bài 17). Chỉ lọc trên máy, không gửi lên máy chủ.
    public var searchText = ""

    /// Danh sách đã tải về (trang đầu, các trang đã cuộn tới, hoặc bản đã lưu offline).
    /// Màn hình hiện `visibleJobs`, không hiện thẳng mảng này.
    /// Đổi thì cập nhật chỉ mục Spotlight (Bài 23): mọi đường tải (trang đầu, tự làm mới, cuộn thêm,
    /// bản đã lưu) đều đi qua đây.
    public private(set) var jobs: [Job] = [] {
        didSet { spotlight?.update(with: jobs) }
    }

    package private(set) var nextCursor: String?
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    public private(set) var errorMessage: String?
    /// Đã tải xong ít nhất một lần (để phân biệt "đang tải lần đầu" với "danh sách rỗng").
    public private(set) var hasLoaded = false
    /// Khác `nil`: danh sách đang hiện là dữ liệu đã lưu lúc này, chưa tải được bản mới từ máy chủ.
    public private(set) var cachedAt: Date?
    /// Lần kéo làm mới gần nhất đã xong (Bài 19): View rung nhẹ, hoặc rung báo lỗi nếu không tải được.
    public private(set) var refreshHaptic: HapticEvent?
    /// Đang nhận cập nhật trực tiếp qua luồng trạng thái của máy chủ (Bài 32).
    public private(set) var isLive = false
    /// Job đang có thao tác vuốt chạy dở (Bài 33): dòng đó tạm không vuốt được nữa, tránh bấm hai lần.
    public private(set) var actingJobID: String?
    /// Lỗi của thao tác vuốt (chưa có API key, máy chủ từ chối…). Tách khỏi `errorMessage`: `errorMessage`
    /// là lỗi TẢI danh sách, hiện thành dòng "Không tải được" kèm nút thử lại, không hợp với lỗi thao tác.
    /// View hiện bằng alert rồi gán `nil` khi người dùng đóng.
    public var actionError: String?

    let pageSize: Int
    private let api: any CIAPI
    /// Nhận bản tóm tắt cho widget mỗi lần tải xong (Bài 11). `nil` = không gửi (unit test cũ, Preview).
    private let summaryPublisher: (any JobSummaryPublishing)?
    /// Bộ nhớ offline của máy chủ đang kết nối (Bài 15). `nil` = không lưu (unit test cũ, Preview).
    private let cache: OfflineCache?
    /// Chỉ mục Spotlight (Bài 23). `nil` = không ghi (unit test cũ, Preview).
    private let spotlight: JobSpotlightIndexer?
    /// Lần cuối ghi danh sách xuống máy, để tự làm mới mỗi 5 giây không ghi liên tục.
    private var lastSavedAt: Date?
    /// Bộ lọc máy chủ đã dùng để trả `jobs`. `nil` = danh sách đầy đủ (hoặc bản đã lưu, cũng đầy đủ).
    /// Khác `filter` khi vừa đổi bộ lọc mà chưa tải được bản mới.
    private var loadedFilter: JobState?
    /// Tên dễ đọc của job ("Chạy test") để tìm kiếm. View truyền vào vì tên này được dịch
    /// bằng `LocalizedStringResource`, chỉ có trên Apple (xem JobSearch.swift).
    private let displayName: (Job) -> String?
    /// Báo lỗi lên Crashlytics (Bài 20). Mặc định không gửi gì (unit test cũ, Preview).
    private let telemetry: Telemetry
    /// Số lần liền không tải được danh sách. Chạm ngưỡng thì báo Crashlytics một lần (non-fatal).
    private(set) var failureStreak = FailureStreak()
    /// Số lần tải đang chờ máy chủ, và các sự kiện luồng đến trong lúc đó (Bài 32). Trang tải về phản ánh
    /// máy chủ lúc NHẬN yêu cầu; sự kiện đến trong lúc chờ có thể mới hơn, nên áp lại sau khi thay danh sách.
    @ObservationIgnored private var loadsInFlight = 0
    @ObservationIgnored private var eventsDuringLoad: [StatusStreamEvent] = []

    public init(
        api: any CIAPI,
        pageSize: Int = AppConfig.jobPageSize,
        summaryPublisher: (any JobSummaryPublishing)? = nil,
        cache: OfflineCache? = nil,
        displayName: @escaping (Job) -> String? = { _ in nil },
        spotlight: JobSpotlightIndexer? = nil,
        telemetry: Telemetry = .disabled
    ) {
        self.api = api
        self.pageSize = pageSize
        self.summaryPublisher = summaryPublisher
        self.cache = cache
        self.displayName = displayName
        self.spotlight = spotlight
        self.telemetry = telemetry
    }

    // MARK: - Tìm kiếm và lọc (Bài 17)

    /// Các job đang hiện: `jobs` sau khi lọc theo ô tìm kiếm VÀ bộ lọc trạng thái.
    ///
    /// Lọc lại trên máy cả khi máy chủ đã lọc sẵn: vừa đổi bộ lọc (chưa tải xong) hoặc mất mạng,
    /// `jobs` vẫn là danh sách đầy đủ. Lọc thêm lần nữa một danh sách đã đúng trạng thái thì không đổi gì.
    public var visibleJobs: [Job] {
        JobSearch.filter(jobs, query: searchText, state: filter, displayName: displayName)
    }

    /// Đang tìm theo chữ (ô tìm kiếm có chữ, không tính khoảng trắng).
    public var isSearching: Bool {
        !JobSearch.terms(of: searchText).isEmpty
    }

    /// Các lựa chọn của bộ lọc, theo thứ tự hiển thị.
    public static let filterOptions: [JobState?] = [nil, .running, .queued, .failed, .succeeded, .cancelled]

    /// Tải trang đầu, thay toàn bộ danh sách (lần đầu, kéo để làm mới).
    public func load() async {
        showCachedJobsIfEmpty()
        isLoading = true
        defer { isLoading = false }
        beginLoad()
        defer { endLoad() }
        let requested = filter
        do {
            let page = try await api.jobs(state: requested, before: nil, limit: pageSize)
            // Đổi bộ lọc trong lúc chờ: kết quả này đã cũ, lần tải của bộ lọc mới sẽ cập nhật
            guard filter == requested else { return }
            jobs = page.jobs
            reapplyEventsDuringLoad()
            loadedFilter = requested
            nextCursor = page.nextCursor
            errorMessage = nil
            cachedAt = nil
            publishSummary(of: page.jobs)
            saveToCache(force: true)
            failureStreak.recordSuccess()
        } catch {
            errorMessage = describe(error)
            reportIfRepeated(error)
        }
        hasLoaded = true
    }

    /// Kéo để làm mới: tải lại trang đầu như `load()`, xong thì báo View rung (Bài 19).
    /// Tự làm mới định kỳ (`refreshHead`) không rung: người dùng không vừa làm gì.
    public func refresh() async {
        await load()
        refreshHaptic = HapticEvent(number: (refreshHaptic?.number ?? 0) + 1,
                                    haptic: HapticRules.refreshFinished(failed: errorMessage != nil))
    }

    /// Thao tác nhanh ngay trên danh sách, khi vuốt một dòng (Bài 33): huỷ, chạy lại hoặc ưu tiên job
    /// mà không phải mở màn chi tiết. Xong thì tải lại trang đầu: job mới của "Chạy lại" hiện lên đầu danh
    /// sách, job vừa huỷ đổi trạng thái. Quy tắc thao tác nào hợp lệ dùng chung với màn chi tiết
    /// (`JobDetailViewModel.canCancel(_:)`…), để vuốt và menu "…" không bao giờ lệch nhau.
    public func perform(_ action: JobDetailViewModel.Action, on job: Job) async {
        guard actingJobID == nil else { return }
        actingJobID = job.id
        defer { actingJobID = nil }
        do {
            switch action {
            case .cancel: _ = try await api.cancel(id: job.id)
            case .retry: _ = try await api.retry(id: job.id)
            case .promote: _ = try await api.promote(id: job.id)
            }
            actionError = nil
        } catch {
            actionError = describe(error)
            return
        }
        await refreshHead()
    }

    /// Tự làm mới định kỳ: tải trang đầu rồi GỘP vào danh sách, không mất các trang đã cuộn tới.
    public func refreshHead() async {
        guard !isLoading, !isLoadingMore else { return }
        let requested = filter
        beginLoad()
        defer { endLoad() }
        do {
            let page = try await api.jobs(state: requested, before: nil, limit: pageSize)
            guard filter == requested else { return }
            if cachedAt != nil || loadedFilter != requested {
                // Đang hiện dữ liệu đã lưu (lần tải đầu bị lỗi): thay hẳn bằng bản mới, không gộp,
                // vì phần đuôi đã lưu có thể đã cũ và không có con trỏ để tải trang tiếp.
                // Tương tự khi vừa đổi bộ lọc mà lần tải trước lỗi: danh sách cũ thuộc bộ lọc khác.
                jobs = page.jobs
                loadedFilter = requested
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
            reapplyEventsDuringLoad()
            errorMessage = nil
            publishSummary(of: page.jobs)
            failureStreak.recordSuccess()
        } catch {
            // Lỗi khi tự làm mới: giữ dữ liệu cũ, chỉ hiện thông báo
            errorMessage = describe(error)
            reportIfRepeated(error)
            return
        }
        await refreshUnfinishedTail()
    }

    /// Hỏi lại các job CHƯA XONG nằm ngoài trang đầu (Bài 26).
    ///
    /// `refreshHead` chỉ tải lại trang đầu; job ở các trang đã cuộn tới giữ nguyên trạng thái lúc tải.
    /// Máy chủ bận có thể có job xếp hàng từ lâu nằm ở trang 2, 3: nó bắt đầu chạy hay xong thì danh
    /// sách vẫn hiện "Đang chờ". Hàm này hỏi lại từng job đó, tối đa `AppConfig.maxConcurrentRequests`
    /// yêu cầu cùng lúc. Job nào hỏi lỗi thì giữ bản cũ, các job khác vẫn được cập nhật.
    func refreshUnfinishedTail() async {
        let headCount = min(pageSize, jobs.count)
        let ids = jobs.dropFirst(headCount).filter { !$0.state.isFinished }.map(\.id)
        guard !ids.isEmpty else { return }
        let requested = filter
        let api = api
        guard let results = try? await Concurrently.results(
            for: ids, maxConcurrent: AppConfig.maxConcurrentRequests, operation: { try await api.job(id: $0) }
        )
        else { return }   // bị huỷ (rời màn hình)

        // Trong lúc chờ, danh sách có thể đã đổi (đổi bộ lọc, kéo để làm mới): chỉ thay job còn trong
        // danh sách HIỆN TẠI, theo mã job, không theo vị trí đã đọc trước khi chờ.
        guard filter == requested else { return }
        let updated = jobs.map { job in
            guard case .success(let fresh)? = results[job.id] else { return job }
            return fresh
        }
        if updated != jobs {
            jobs = updated
            saveToCache(force: false)
        }
    }

    /// Cuộn tới gần cuối danh sách thì tải trang tiếp theo ("cuộn vô hạn").
    public func loadMoreIfNeeded(after job: Job) async {
        guard let cursor = nextCursor, !isLoadingMore,
              let index = jobs.firstIndex(where: { $0.id == job.id }), index >= jobs.count - 5
        else { return }

        isLoadingMore = true
        defer { isLoadingMore = false }
        let requested = filter
        do {
            let page = try await api.jobs(state: requested, before: cursor, limit: pageSize)
            // Đổi bộ lọc trong lúc chờ: trang này thuộc bộ lọc cũ, bỏ qua
            guard filter == requested else { return }
            jobs = JobList.appendPage(page.jobs, to: jobs)
            nextCursor = page.nextCursor
            saveToCache(force: true)
        } catch {
            errorMessage = describe(error)
        }
    }

    // MARK: - Cập nhật trực tiếp (Bài 32)

    /// Giữ danh sách luôn mới cho tới khi Task bị huỷ (gọi trong `.task` của View, rời màn hình là dừng).
    ///
    /// Chạy song song hai việc:
    /// 1. Nghe luồng trạng thái của máy chủ (`StatusEventFollower`): job mới/đổi hiện ngay.
    /// 2. Tự tải lại trang đầu định kỳ: mỗi `interval` như trước Bài 32, hoặc mỗi
    ///    `AppConfig.Streaming.backupRefresh` (30 giây) khi luồng đang chạy: chỉ để phòng lỡ sự kiện.
    ///
    /// `catchUp`: quay lại màn hình (đổi tab rồi về) khi danh sách đã tải từ trước. Lúc rời màn hình luồng
    /// đã đóng, job tạo trong lúc đó (ví dụ vừa bấm Build ở tab Build) không có sự kiện nào gửi tới, mà
    /// lần tự làm mới đầu tiên phải chờ hết `interval`: tải lại trang đầu NGAY, song song với lúc mở luồng.
    /// Sự kiện đến trong lúc tải vẫn được áp lại sau (`reapplyEventsDuringLoad`), không bị trang cũ ghi đè.
    ///
    /// `withDiscardingTaskGroup`: hai Task con, huỷ Task cha thì cả hai bị huỷ; không cần kết quả.
    public func keepUpdated(
        every interval: Duration,
        catchUp: Bool = false,
        clock: any Clock<Duration> = ContinuousClock()
    ) async {
        await withDiscardingTaskGroup { group in
            group.addTask { await self.followServerEvents(clock: clock) }
            group.addTask {
                if catchUp { await self.refreshHead() }
                await self.refreshPeriodically(every: interval, clock: clock)
            }
        }
    }

    func followServerEvents(clock: any Clock<Duration>) async {
        await StatusEventFollower(api: api, clock: clock).run(
            setLive: { isLive = $0 },
            handle: { apply($0) },
            // Luồng trạng thái không phát lại: rớt rồi nối lại thì tải lại trang đầu cho chắc
            reconnected: { await refreshHead() }
        )
    }

    func refreshPeriodically(every interval: Duration, clock: any Clock<Duration>) async {
        while !Task.isCancelled {
            let wait = isLive ? max(interval, AppConfig.Streaming.backupRefresh) : interval
            do {
                try await clock.sleep(for: wait)
            } catch {
                return   // bị huỷ
            }
            await refreshHead()
        }
    }

    /// Áp một sự kiện của luồng trạng thái vào danh sách.
    private func apply(_ event: StatusStreamEvent) {
        if loadsInFlight > 0 { eventsDuringLoad.append(event) }
        applyToList(event)
    }

    private func applyToList(_ event: StatusStreamEvent) {
        let updated: [Job]
        switch event {
        case .jobUpsert(let job):
            updated = JobList.upsert(job, into: jobs, filter: loadedFilter)
        case .jobRemoved(let id):
            updated = JobList.remove(id: id, from: jobs)
        case .connected, .status, .ignored:
            return   // hàng đợi là việc của tab Máy chủ
        }
        guard updated != jobs else { return }   // không đổi thì không vẽ lại
        jobs = updated
        saveToCache(force: false)
    }

    private func beginLoad() {
        loadsInFlight += 1
    }

    private func endLoad() {
        loadsInFlight -= 1
        if loadsInFlight == 0 { eventsDuringLoad = [] }
    }

    /// Vừa thay danh sách bằng trang tải về: áp lại các sự kiện đến trong lúc chờ (mới hơn trang đó).
    private func reapplyEventsDuringLoad() {
        for event in eventsDuringLoad {
            applyToList(event)
        }
    }

    // MARK: - Báo lỗi (Bài 20)

    /// Không tải được danh sách: đếm, lỗi lặp lại tới ngưỡng thì báo Crashlytics MỘT lần (non-fatal).
    /// Chỉ gửi loại lỗi và mã lỗi (`NonFatalReport`), không gửi địa chỉ máy chủ hay câu lỗi.
    private func reportIfRepeated(_ error: any Error) {
        // Bị huỷ (rời màn hình giữa chừng) thì không phải lỗi mạng: URLSession báo huỷ cũng thành lỗi
        guard !(error is CancellationError), !Task.isCancelled else { return }
        if failureStreak.recordFailure() {
            telemetry.record(NonFatalReport(error, context: NonFatalReport.Context.jobList,
                                            consecutiveFailures: failureStreak.count))
        }
    }

    // MARK: - Bộ nhớ offline

    /// Mở màn hình lần đầu (hoặc vừa đổi bộ lọc): hiện ngay danh sách đã lưu trong lúc chờ máy chủ.
    /// Bản đã lưu luôn là danh sách "Tất cả"; đang chọn bộ lọc thì `visibleJobs` lọc nó ngay trên máy
    /// (Bài 17), nên mất mạng vẫn lọc được.
    private func showCachedJobsIfEmpty() {
        guard jobs.isEmpty, let cached = cache?.jobs(), !cached.jobs.isEmpty else { return }
        jobs = cached.jobs
        loadedFilter = nil
        nextCursor = nil   // trang sau chỉ tải được khi đã có dữ liệu mới từ máy chủ
        cachedAt = cached.savedAt
    }

    /// Ghi danh sách đang hiện xuống máy. `force == false` (tự làm mới) thì cách lần ghi trước
    /// ít nhất `OfflineCachePolicy.minimumJobSaveInterval`.
    /// Chỉ lưu danh sách đầy đủ: danh sách máy chủ đã lọc (chỉ job lỗi…) không phải toàn cảnh.
    private func saveToCache(force: Bool) {
        guard filter == nil, loadedFilter == nil, let cache else { return }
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
