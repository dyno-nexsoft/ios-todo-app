import CIModels
import CINetworking
import CIShared
import Foundation

// Phần của app (không nằm trong widget extension): dựng dữ liệu Live Activity từ `Job` và cập nhật
// nó khi app đang mở. Logic thuần, chạy được `swift test` trên Windows. Phần gọi ActivityKit
// nằm ở LiveBuildActivities.swift.

public extension BuildActivityPhase {
    init(_ state: JobState) {
        switch state {
        case .queued: self = .queued
        case .running: self = .running
        case .succeeded: self = .succeeded
        case .failed: self = .failed
        case .cancelled: self = .cancelled
        case .unknown: self = .unknown
        }
    }
}

public extension BuildActivityAttributes {
    /// Công tắc "Live Activity khi build" trong Cài đặt (UserDefaults.standard).
    static let enabledKey = "liveActivity.build"

    /// - Parameter jobName: tên dễ đọc đã dịch ("Build ứng dụng"), hoặc tên action gốc.
    init(job: Job, jobName: String) {
        self.init(jobID: job.id, runNumber: job.runNumber, jobName: jobName)
    }
}

public extension BuildActivityAttributes.ContentState {
    init(job: Job) {
        let line = (job.failure ?? job.lastLine)
            .map { JobFormat.withoutLeadingSymbol($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        self.init(
            phase: BuildActivityPhase(job.state),
            lastLine: line.flatMap { $0.isEmpty ? nil : Self.shortened($0) },
            startedAt: job.startedAt,
            finishedAt: job.finishedAt
        )
    }

    /// Cắt dòng dài còn `maxLineLength` ký tự, ký tự cuối là "…".
    static func shortened(_ line: String) -> String {
        let limit = BuildActivityAttributes.maxLineLength
        guard line.count > limit else { return line }
        return String(line.prefix(limit - 1)) + "…"
    }
}

/// Một Live Activity đang hiện, đọc từ ActivityKit. Chỉ gồm dữ liệu `Sendable`: đối tượng `Activity`
/// của ActivityKit không `Sendable`, nên không mang nó qua lại giữa các luồng (xem LiveBuildActivities.swift).
public struct RunningBuildActivity: Equatable, Sendable {
    /// `Activity.id`: dùng để tìm lại Live Activity khi cập nhật.
    public let id: String
    public let jobID: String
    public let state: BuildActivityAttributes.ContentState
    public let staleDate: Date?

    public init(id: String, jobID: String, state: BuildActivityAttributes.ContentState, staleDate: Date?) {
        self.id = id
        self.jobID = jobID
        self.state = state
        self.staleDate = staleDate
    }

    /// Có cần gửi bản cập nhật không: trạng thái đổi, hoặc bản hiện tại sắp "cũ" (còn dưới nửa
    /// `staleInterval`). Không đổi gì thì thôi: iOS giới hạn số lần cập nhật Live Activity.
    func needsUpdate(to newState: BuildActivityAttributes.ContentState, now: Date) -> Bool {
        if newState != state { return true }
        guard let staleDate else { return false }
        return staleDate.timeIntervalSince(now) < BuildActivityAttributes.staleInterval / 2
    }
}

/// Đọc, cập nhật, kết thúc Live Activity. App dùng `LiveBuildActivities` (ActivityKit),
/// unit test dùng bản giả ghi lại.
public protocol BuildActivityManaging: Sendable {
    func running() async -> [RunningBuildActivity]
    func update(_ id: String, to state: BuildActivityAttributes.ContentState, staleDate: Date) async
    /// - Parameter state: trạng thái cuối, `nil` = giữ nguyên nội dung đang hiện.
    func end(_ id: String, with state: BuildActivityAttributes.ContentState?, dismissal: BuildActivityDismissal) async
}

/// Một thay đổi watcher vừa làm, để unit test kiểm tra.
enum BuildActivityChange: Equatable, Sendable {
    case updated(jobID: String, phase: BuildActivityPhase)
    case ended(jobID: String, dismissal: BuildActivityDismissal)
}

/// Hỏi máy chủ định kỳ khi app đang mở, cập nhật Live Activity của các build đang chạy.
///
/// Giống `JobWatcher` (Bài 9): app bị iOS tạm dừng thì vòng lặp cũng dừng, và Live Activity đứng yên
/// ở trạng thái cuối app gửi. Muốn cập nhật cả khi app đã đóng, máy chủ phải gửi push của ActivityKit
/// qua APNs (cần tài khoản Apple Developer trả phí), xem docs/bai-14-live-activities.md.
///
/// Watcher không tự nhớ job nào đang được theo dõi: mỗi lần hỏi, nó đọc danh sách Live Activity
/// từ ActivityKit. Nhờ vậy app bị tắt hẳn rồi mở lại vẫn tiếp tục cập nhật đúng các Live Activity cũ.
@MainActor
public final class BuildActivityWatcher {
    private let api: any CIAPI
    private let activities: any BuildActivityManaging

    public init(api: any CIAPI, activities: any BuildActivityManaging) {
        self.api = api
        self.activities = activities
    }

    /// Hỏi máy chủ một lần cho mỗi Live Activity đang hiện.
    @discardableResult
    func check(now: Date = .now) async -> [BuildActivityChange] {
        var changes: [BuildActivityChange] = []
        for activity in await activities.running() {
            let job: Job
            do {
                job = try await api.job(id: activity.jobID)
            } catch CIError.server(404, _, _) {
                // Job không còn trên máy chủ (hoặc đã đổi sang máy chủ khác): gỡ Live Activity
                await activities.end(activity.id, with: nil, dismissal: .immediate)
                changes.append(.ended(jobID: activity.jobID, dismissal: .immediate))
                continue
            } catch {
                continue   // lỗi mạng: giữ nguyên, thử lại ở lần sau
            }

            let state = BuildActivityAttributes.ContentState(job: job)
            if state.phase.isFinished {
                let dismissal = BuildActivityDismissal.forPhase(state.phase, now: now)
                await activities.end(activity.id, with: state, dismissal: dismissal)
                changes.append(.ended(jobID: job.id, dismissal: dismissal))
            } else if activity.needsUpdate(to: state, now: now) {
                await activities.update(activity.id, to: state,
                                        staleDate: now.addingTimeInterval(BuildActivityAttributes.staleInterval))
                changes.append(.updated(jobID: job.id, phase: state.phase))
            }
        }
        return changes
    }

    /// Hỏi mãi tới khi Task bị huỷ. Gọi trong `.task` của View để tự dừng khi View biến mất.
    public func run() async {
        while !Task.isCancelled {
            await check()
            try? await Task.sleep(for: AppConfig.Refresh.jobDetail)
        }
    }
}
