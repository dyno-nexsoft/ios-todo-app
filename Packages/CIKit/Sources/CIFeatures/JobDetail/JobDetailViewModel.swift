import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

/// ViewModel màn chi tiết job: tải lại job định kỳ khi chưa xong, và các thao tác huỷ / chạy lại / ưu tiên.
@MainActor
@Observable
public final class JobDetailViewModel {
    public enum Action: Equatable, Sendable {
        case cancel, retry, promote
    }

    public private(set) var job: Job
    public private(set) var errorMessage: String?
    /// Thao tác đang chạy (để làm mờ nút, tránh bấm hai lần).
    public private(set) var runningAction: Action?
    /// Job mới sinh ra sau khi bấm "Chạy lại": màn hình chuyển sang job đó.
    public var retriedJob: Job?

    private let api: any CIAPI

    public init(api: any CIAPI, job: Job) {
        self.api = api
        self.job = job
    }

    public var canCancel: Bool { Self.canCancel(job) }
    public var canRetry: Bool { Self.canRetry(job) }
    public var canPromote: Bool { Self.canPromote(job) }

    // Quy tắc dùng chung cho menu "…" của màn chi tiết và thao tác vuốt trên danh sách (Bài 33).
    public static func canCancel(_ job: Job) -> Bool { !job.state.isFinished }
    public static func canRetry(_ job: Job) -> Bool { job.state.isFinished }
    public static func canPromote(_ job: Job) -> Bool { job.state == .queued && job.promoted != true }

    /// Một tham số của job. `Identifiable` để dùng trực tiếp trong `ForEach`.
    public struct Parameter: Identifiable, Sendable {
        public let id: String
        public let value: JSONValue
    }

    /// Tham số của job, sắp xếp theo tên để hiển thị ổn định
    /// (Dictionary không có thứ tự, mỗi lần duyệt có thể ra thứ tự khác).
    public var sortedParameters: [Parameter] {
        (job.actionParams ?? [:])
            .map { Parameter(id: $0.key, value: $0.value) }
            .sorted { $0.id < $1.id }
    }

    public func reload() async {
        do {
            let latest = try await api.job(id: job.id)
            if latest != job { job = latest }   // không đổi thì không vẽ lại
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    /// Tải lại định kỳ (`AppConfig.Refresh.jobDetail`) cho tới khi job kết thúc. Gọi trong `.task` để tự dừng khi rời màn hình.
    public func followUntilFinished() async {
        while !Task.isCancelled, !job.state.isFinished {
            try? await Task.sleep(for: AppConfig.Refresh.jobDetail)
            guard !Task.isCancelled else { return }
            await reload()
        }
    }

    public func perform(_ action: Action) async {
        runningAction = action
        defer { runningAction = nil }
        do {
            switch action {
            case .cancel:
                job = try await api.cancel(id: job.id)
            case .promote:
                job = try await api.promote(id: job.id)
            case .retry:
                retriedJob = try await api.retry(id: job.id)
            }
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }
}
