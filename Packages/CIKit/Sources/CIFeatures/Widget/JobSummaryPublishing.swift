import CIModels
import Foundation

// Phần của app (không nằm trong widget extension): làm bản tóm tắt từ danh sách job.
// Logic thuần, chạy được `swift test` trên Windows. Phần gọi WidgetKit nằm ở WidgetSummaryPublisher.swift.

/// Nơi nhận bản tóm tắt mỗi lần danh sách job được tải. App dùng `WidgetSummaryPublisher`
/// (ghi vào App Group rồi bảo widget vẽ lại), unit test dùng bản ghi lại.
///
/// `@MainActor`: JobsViewModel gọi từ main thread, và WidgetCenter cũng nên gọi từ đó.
@MainActor
public protocol JobSummaryPublishing {
    func publish(_ summary: JobSummary)
}

public extension JobSummary {
    /// Tóm tắt một trang job (mới nhất trước, như máy chủ trả về).
    ///
    /// Chỉ tính trong trang app vừa tải (30 job mới nhất): job đang chạy và đang chờ luôn là job
    /// mới nên nằm trong trang đầu; job lỗi cũ hơn thế thì không còn "gần nhất" nữa.
    init(jobs: [Job], now: Date) {
        let failed = jobs.first { $0.state == .failed }
        self.init(
            running: jobs.filter { $0.state == .running }.count,
            queued: jobs.filter { $0.state == .queued }.count,
            latestFailure: failed.map { job in
                Failure(
                    id: job.id,
                    runNumber: job.runNumber,
                    title: job.title,
                    message: (job.failure ?? job.lastLine).map(JobFormat.withoutLeadingSymbol)
                )
            },
            updatedAt: now
        )
    }
}
