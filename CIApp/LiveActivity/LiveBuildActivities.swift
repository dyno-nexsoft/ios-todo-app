import ActivityKit
import CIFeatures
import CIModels
import CIShared
import Foundation
import os

/// Ghi đường đi của Live Activity vào unified log (xem bằng app Console trên Mac), giống `notificationLog`.
let liveActivityLog = Logger(subsystem: AppIdentifiers.logSubsystem, category: "live-activity")

/// Bắt đầu, cập nhật, kết thúc Live Activity bằng ActivityKit.
///
/// Swift 6: lớp `Activity` của ActivityKit KHÔNG `Sendable`, còn `update(_:)` và `end(_:dismissalPolicy:)`
/// là hàm `async` không gắn actor (từ Xcode 26.4, trình biên dịch gọi chúng là `@concurrent`). Giữ một
/// `Activity` trong thuộc tính của class `@MainActor` rồi gọi `await activity.update(...)` thì trình
/// biên dịch báo "Sending 'activity' risks causing data races": đối tượng thuộc main actor bị đưa
/// sang chạy ở luồng khác.
///
/// Cách làm ở đây: KHÔNG giữ `Activity` ở đâu cả. Chỉ giữ `id` (chuỗi, `Sendable`). Mỗi lần cần, hàm
/// `async` không gắn actor của struct này tìm lại đối tượng trong `Activity.activities`. Đối tượng đó
/// là biến cục bộ, chưa thuộc actor nào, nên gọi `update`/`end` trên nó không vi phạm gì.
struct LiveBuildActivities: BuildActivityManaging {
    private typealias BuildActivity = Activity<BuildActivityAttributes>

    /// Người dùng có cho phép Live Activity không (Cài đặt của iPhone → CI → Live Activity).
    /// Thiếu khoá `NSSupportsLiveActivities` trong Info.plist thì luôn là `false`.
    static var areEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// Bắt đầu Live Activity cho job vừa tạo. App phải đang ở trên màn hình (iOS từ chối khi app ở nền).
    ///
    /// `request` là hàm đồng bộ (không `async`); `@MainActor` vì được gọi từ View, và đọc `job.displayName`.
    /// - Returns: `false` nếu Live Activity bị tắt hoặc iOS từ chối (ví dụ quá nhiều Live Activity).
    @MainActor
    @discardableResult
    static func start(for job: Job, now: Date = .now) -> Bool {
        guard areEnabled else {
            liveActivityLog.notice("Live Activity đang bị tắt trong Cài đặt của iPhone")
            return false
        }
        // Dịch tên job ngay bây giờ, theo ngôn ngữ của app (extension không biết cách đặt tên job)
        let name = job.displayName.map { String(localized: $0) } ?? job.title
        let attributes = BuildActivityAttributes(job: job, jobName: name)
        let content = ActivityContent(
            state: BuildActivityAttributes.ContentState(job: job),
            staleDate: now.addingTimeInterval(BuildActivityAttributes.staleInterval)
        )
        do {
            // pushType nil: không xin push token. Cập nhật bằng push cần máy chủ gửi qua APNs và
            // tài khoản Apple Developer trả phí (xem docs/bai-14-live-activities.md).
            let activity = try BuildActivity.request(attributes: attributes, content: content, pushType: nil)
            liveActivityLog.notice("Bắt đầu Live Activity \(activity.id, privacy: .public) cho job \(job.id, privacy: .public)")
            return true
        } catch {
            liveActivityLog.error("Không bắt đầu được Live Activity: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    // MARK: - BuildActivityManaging

    func running() async -> [RunningBuildActivity] {
        BuildActivity.activities
            .filter { $0.activityState == .active || $0.activityState == .stale }
            .map { activity in
                RunningBuildActivity(id: activity.id,
                                     jobID: activity.attributes.jobID,
                                     state: activity.content.state,
                                     staleDate: activity.content.staleDate)
            }
    }

    func update(_ id: String, to state: BuildActivityAttributes.ContentState, staleDate: Date) async {
        guard let activity = Self.find(id) else { return }
        await activity.update(ActivityContent(state: state, staleDate: staleDate))
        liveActivityLog.notice("Cập nhật Live Activity \(id, privacy: .public): \(state.phase.rawValue, privacy: .public)")
    }

    func end(_ id: String, with state: BuildActivityAttributes.ContentState?,
             dismissal: BuildActivityDismissal) async {
        guard let activity = Self.find(id) else { return }
        let content = state.map { ActivityContent(state: $0, staleDate: nil) }
        await activity.end(content, dismissalPolicy: Self.policy(for: dismissal))
        liveActivityLog.notice("Kết thúc Live Activity \(id, privacy: .public)")
    }

    /// Tắt công tắc trong Cài đặt: gỡ mọi Live Activity của app ngay.
    func endAll() async {
        for activity in BuildActivity.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    // MARK: - Hỗ trợ

    private static func find(_ id: String) -> BuildActivity? {
        BuildActivity.activities.first { $0.id == id }
    }

    private static func policy(for dismissal: BuildActivityDismissal) -> ActivityUIDismissalPolicy {
        switch dismissal {
        case .immediate: .immediate
        case .systemDefault: .default
        case .after(let date): .after(date)
        }
    }
}
