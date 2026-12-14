import Foundation

/// Gửi thông báo "job đã xong". App dùng `JobNotifier` (UserNotifications), unit test dùng bản ghi lại.
///
/// `Sendable`: watcher chạy trên MainActor gọi sang notifier, nên notifier phải an toàn khi dùng
/// từ nhiều luồng.
protocol JobFinishNotifying: Sendable {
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
        let unfinished = Set(previous.filter { !$0.state.isFinished }.map(\.id))
        return current.filter { $0.state.isFinished && unfinished.contains($0.id) }
    }
}

/// Hỏi máy chủ định kỳ khi app đang mở, thấy job xong thì gửi thông báo.
///
/// Đây là cách duy nhất khi máy chủ không gửi push: app bị iOS tạm dừng thì vòng lặp cũng dừng.
/// Muốn được báo cả khi app đã đóng, máy chủ phải gửi push qua APNs (cần tài khoản Apple
/// Developer trả phí). CI thử đường push đó trên Simulator bằng `xcrun simctl push`.
@MainActor
final class JobWatcher {
    private let api: any CIAPI
    private let notifier: any JobFinishNotifying
    /// Trang job của lần hỏi trước. `nil` = chưa hỏi lần nào (lần đầu chỉ ghi nhận, không báo).
    private var previous: [Job]?

    init(api: any CIAPI, notifier: any JobFinishNotifying) {
        self.api = api
        self.notifier = notifier
    }

    /// Hỏi máy chủ một lần.
    /// - Returns: các job vừa xong (đã gửi thông báo), để unit test kiểm tra.
    @discardableResult
    func check() async -> [Job] {
        // Lỗi mạng: bỏ qua lần này, giữ trang cũ để so ở lần sau
        guard let page = try? await api.jobs(state: nil, before: nil, limit: AppConfig.jobPageSize) else {
            return []
        }
        let before = previous
        previous = page.jobs
        guard let before else { return [] }

        let finished = JobWatch.newlyFinished(previous: before, current: page.jobs)
        for job in finished {
            await notifier.jobFinished(job)
        }
        return finished
    }

    /// Hỏi mãi tới khi Task bị huỷ. Gọi trong `.task` của View để tự dừng khi View biến mất.
    func run() async {
        while !Task.isCancelled {
            await check()
            try? await Task.sleep(for: AppConfig.Refresh.jobList)
        }
    }
}
