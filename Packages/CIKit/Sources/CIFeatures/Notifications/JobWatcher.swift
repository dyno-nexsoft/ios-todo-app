import CIModels
import CINetworking
import CIShared
import Foundation

/// Gửi thông báo "job đã xong". App dùng `JobNotifier` (UserNotifications), unit test dùng bản ghi lại.
///
/// `Sendable`: watcher chạy trên MainActor gọi sang notifier, nên notifier phải an toàn khi dùng
/// từ nhiều luồng.
public protocol JobFinishNotifying: Sendable {
    func jobFinished(_ job: Job) async
}

/// Logic thuần: tìm job vừa chuyển sang trạng thái kết thúc giữa hai lần hỏi máy chủ.
enum JobWatch {
    /// Job có trong `previous` mà CHƯA xong, nay có trong `current` và ĐÃ xong
    /// (thành công, lỗi hoặc huỷ).
    ///
    /// Job đã xong từ trước thì không báo lại. Job vừa tạo VÀ xong trọn giữa hai lần hỏi
    /// (nhanh hơn `AppConfig.Refresh.jobList`) thì không báo, vì lần trước chưa thấy nó.
    static func newlyFinished(previous: [Job], current: [Job]) -> [Job] {
        newlyFinished(unfinishedIDs: Set(previous.filter { !$0.state.isFinished }.map(\.id)), current: current)
    }

    /// Như trên, khi lần trước chỉ còn lưu id các job chưa xong (xem `SeenJobs`, Bài 23).
    static func newlyFinished(unfinishedIDs: Set<String>, current: [Job]) -> [Job] {
        current.filter { $0.state.isFinished && unfinishedIDs.contains($0.id) }
    }
}

/// Hỏi máy chủ định kỳ khi app đang mở, thấy job xong thì gửi thông báo.
///
/// App bị iOS tạm dừng thì vòng lặp cũng dừng. Khi app đã đóng, iOS thỉnh thoảng đánh thức app
/// để làm mới nền (Bài 23, `BackgroundRefresher`); muốn được báo NGAY thì máy chủ phải gửi push qua
/// APNs (cần tài khoản Apple Developer trả phí). CI thử đường push đó trên Simulator bằng `xcrun simctl push`.
@MainActor
public final class JobWatcher {
    private let api: any CIAPI
    private let notifier: any JobFinishNotifying
    /// Lần thấy gần nhất lưu xuống máy (Bài 23), dùng chung với lần chạy nền. `nil` = chỉ nhớ trong RAM.
    private let seenJobs: SeenJobsStore?
    /// Trang job của lần hỏi trước. `nil` = chưa hỏi lần nào (lần đầu chỉ ghi nhận, không báo).
    /// Chỉ dùng khi không có `seenJobs`.
    private var previous: [Job]?

    /// - Parameter seenJobs: có thì đọc và ghi "lần thấy gần nhất" vào đó thay vì chỉ nhớ trong RAM:
    ///   vòng theo dõi tạo lại (app trở lại từ nền) vẫn biết job nào lần trước còn đang chạy, và lần
    ///   chạy nền không báo lại job vòng này đã báo.
    public init(api: any CIAPI, notifier: any JobFinishNotifying, seenJobs: SeenJobsStore? = nil) {
        self.api = api
        self.notifier = notifier
        self.seenJobs = seenJobs
    }

    /// Hỏi máy chủ một lần.
    /// - Returns: các job vừa xong (đã gửi thông báo), để unit test kiểm tra.
    @discardableResult
    func check() async -> [Job] {
        // Lỗi mạng: bỏ qua lần này, giữ trang cũ để so ở lần sau
        guard let page = try? await api.jobs(state: nil, before: nil, limit: AppConfig.jobPageSize) else {
            return []
        }
        let finished: [Job]
        if let seenJobs {
            let now = Date.now
            finished = JobWatch.newlyFinished(since: seenJobs.load(), current: page.jobs, now: now)
            seenJobs.save(SeenJobs(jobs: page.jobs, seenAt: now))
        } else {
            let before = previous
            previous = page.jobs
            guard let before else { return [] }
            finished = JobWatch.newlyFinished(previous: before, current: page.jobs)
        }
        for job in finished {
            await notifier.jobFinished(job)
        }
        return finished
    }

    /// Hỏi mãi tới khi Task bị huỷ. Gọi trong `.task` của View để tự dừng khi View biến mất.
    public func run() async {
        while !Task.isCancelled {
            await check()
            try? await Task.sleep(for: AppConfig.Refresh.jobList)
        }
    }
}
