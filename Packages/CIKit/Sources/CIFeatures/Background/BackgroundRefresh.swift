import CIModels
import CINetworking
import CIShared
import Foundation

// Bài 23: làm mới nền. File này là logic thuần (chỉ Foundation), KHÔNG import BackgroundTasks hay
// SwiftUI, nên unit test chạy được cả bằng `swift test` trên Windows. Phần gọi iOS (BGTaskScheduler,
// `.backgroundTask` của SwiftUI) nằm ở AppRefresh.swift. Xem docs/bai-23-chay-nen-va-spotlight.md.

/// Hằng số và quy tắc của việc làm mới nền.
public enum BackgroundRefresh {
    /// Tên tác vụ làm mới nền. Phải có trong `BGTaskSchedulerPermittedIdentifiers` của
    /// Config/CIApp-Info.plist, nếu không iOS từ chối lên lịch (unit test BackgroundInfoPlistTests kiểm tra).
    public static let taskIdentifier = AppIdentifiers.backgroundRefreshTask

    /// Xin iOS đánh thức app sớm nhất sau 15 phút. Đây chỉ là mốc SỚM NHẤT: iOS tự quyết định giờ
    /// chạy thật (tuỳ pin, mạng, thói quen dùng app), có khi vài giờ sau, có khi không chạy.
    static let minimumInterval: TimeInterval = 15 * 60

    /// Một lần chạy nền báo tối đa chừng này job, để không dội cả loạt thông báo lên màn hình khoá.
    static let maximumNotifications = 5

    /// Thời điểm sớm nhất cho lần chạy nền tiếp theo (`BGAppRefreshTaskRequest.earliestBeginDate`).
    public static func earliestBeginDate(after now: Date) -> Date {
        now.addingTimeInterval(minimumInterval)
    }

    /// Chọn job cần báo trong các job vừa xong.
    /// - Parameter notificationsEnabled: công tắc "Báo khi job xong" trong Cài đặt. Tắt thì không báo
    ///   gì (lần chạy nền vẫn cập nhật widget).
    /// - Returns: job lỗi trước (cần chú ý hơn), rồi tới các job khác, giữ thứ tự máy chủ trả về
    ///   (mới nhất trước); tối đa `maximumNotifications` job.
    static func jobsToNotify(_ finished: [Job], notificationsEnabled: Bool) -> [Job] {
        guard notificationsEnabled else { return [] }
        let failed = finished.filter { $0.state == .failed }
        let others = finished.filter { $0.state != .failed }
        return Array((failed + others).prefix(maximumNotifications))
    }
}

/// Một lần làm mới nền: hỏi máy chủ, báo job vừa xong, cập nhật widget, ghi lại lần thấy này.
///
/// Không biết gì về BackgroundTasks: AppRefresh.swift gọi `run()` khi iOS đánh thức app, unit test
/// gọi thẳng với máy chủ giả lập và bản ghi lại thông báo. Mọi phụ thuộc truyền qua init
/// (Dependency Injection), giống `JobWatcher`.
///
/// `@MainActor`: `JobSummaryPublishing` (widget) và `SeenJobsStore` dùng trên main thread.
@MainActor
public struct BackgroundRefresher {
    public let api: any CIAPI
    public let notifier: any JobFinishNotifying
    /// Widget (Bài 11). `nil` = không cập nhật (unit test không cần).
    public let summaryPublisher: (any JobSummaryPublishing)?
    public let seenJobs: SeenJobsStore
    public let notificationsEnabled: Bool

    public init(
        api: any CIAPI,
        notifier: any JobFinishNotifying,
        summaryPublisher: (any JobSummaryPublishing)?,
        seenJobs: SeenJobsStore,
        notificationsEnabled: Bool
    ) {
        self.api = api
        self.notifier = notifier
        self.summaryPublisher = summaryPublisher
        self.seenJobs = seenJobs
        self.notificationsEnabled = notificationsEnabled
    }

    /// - Returns: các job đã báo; `nil` nếu không hỏi được máy chủ (mất mạng…). Khi đó lần thấy
    ///   cũ giữ nguyên để lần chạy sau so sánh.
    @discardableResult
    public func run(now: Date = .now) async -> [Job]? {
        guard let page = try? await api.jobs(state: nil, before: nil, limit: AppConfig.jobPageSize) else {
            return nil
        }
        let finished = JobWatch.newlyFinished(since: seenJobs.load(), current: page.jobs, now: now)
        // Ghi lần thấy TRƯỚC khi gửi thông báo: iOS có thể dừng app bất cứ lúc nào khi hết giờ chạy nền,
        // ghi trước thì lần sau không báo lại.
        seenJobs.save(SeenJobs(jobs: page.jobs, seenAt: now))
        summaryPublisher?.publish(JobSummary(jobs: page.jobs, now: now))

        let toNotify = BackgroundRefresh.jobsToNotify(finished, notificationsEnabled: notificationsEnabled)
        for job in toNotify {
            await notifier.jobFinished(job)
        }
        return toNotify
    }
}
