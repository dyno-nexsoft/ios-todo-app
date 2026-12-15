import CIFeatures
import CIModels
import CINetworking
import CIWidgetUI
import SwiftUI
import Testing
import UIKit
@testable import CIApp

/// Snapshot test (Bài 22): 6 thành phần giao diện ổn định (Bài 27 thêm widget tương tác), mỗi cái sáng + tối, so với ảnh mẫu trong
/// `CIAppTests/__Snapshots__/`. Cách làm và quy trình cập nhật ảnh mẫu: docs/bai-22-snapshot-va-hieu-nang.md
///
/// Chọn thành phần không phụ thuộc thời gian thực, mạng hay animation:
/// - không dùng `createdAt` ("25 phút trước" tính theo giờ thật lúc chạy);
/// - job đang chạy không có `startedAt` (thời gian chạy đếm theo giờ thật);
/// - Live Activity ở trạng thái đã xong: đồng hồ đứng yên ở tổng thời gian chạy.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode). Bộ so ảnh (module CISnapshot) có unit test
/// chạy cả trên Windows.
@MainActor
struct ComponentSnapshotTests {
    /// 9:41 UTC, giống ảnh widget và Live Activity của Bài 11, 14.
    private static let now = Date(timeIntervalSince1970: 1_800_006_060)

    // MARK: - Dòng job, mọi trạng thái

    /// Một job mỗi trạng thái, như trong danh sách job (Bài 3).
    static func rowJobs() -> [Job] {
        func minutesAgo(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        return [
            Job(id: "j-snap-111", state: .running, actionName: "xcode.build", createdBy: "taylor",
                lastLine: "▶ Compiling NotesKit (iPhone)", runNumber: 111),
            Job(id: "j-snap-110", state: .queued, actionName: "xcode.test", createdBy: "sam", runNumber: 110),
            Job(id: "j-snap-109", state: .succeeded, actionName: "xcode.archive", createdBy: "taylor",
                startedAt: minutesAgo(15), finishedAt: minutesAgo(9.5), lastLine: "✅ Succeeded", runNumber: 109),
            Job(id: "j-snap-107", state: .failed, actionName: "xcode.test", createdBy: "sam",
                startedAt: minutesAgo(30), finishedAt: minutesAgo(25.5), lastLine: "❌ Failed (exit 65)",
                runNumber: 107, failure: "🧪 2 tests failed on the iPhone simulator."),
            Job(id: "j-snap-106", state: .cancelled, actionName: "xcode.clean", createdBy: "alex",
                startedAt: minutesAgo(40), finishedAt: minutesAgo(39), lastLine: "⏹ Cancelled", runNumber: 106),
        ]
    }

    @Test(arguments: SnapshotAppearance.allCases)
    func jobRows(appearance: SnapshotAppearance) throws {
        let view = VStack(spacing: 0) {
            ForEach(Self.rowJobs()) { job in
                JobRow(job: job)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xs)
                Divider()
                    .padding(.leading, Spacing.md)
            }
        }
        .background(Color.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .padding(Spacing.md)
        try ViewSnapshot.verify(view, named: "dong-job", appearance: appearance, size: CGSize(width: 390, height: 520))
    }

    // MARK: - Icon trạng thái

    /// Icon và tên của mọi trạng thái, kể cả trạng thái lạ máy chủ mới thêm (`.unknown`).
    @Test(arguments: SnapshotAppearance.allCases)
    func stateBadges(appearance: SnapshotAppearance) throws {
        let states: [JobState] = [.running, .queued, .succeeded, .failed, .cancelled, .unknown("paused")]
        let view = VStack(alignment: .leading, spacing: Spacing.sm) {
            ForEach(states, id: \.self) { state in
                HStack(spacing: Spacing.sm) {
                    JobStateIcon(state: state)
                    Text(state.title)
                        .foregroundStyle(state.color)
                }
            }
        }
        .padding(Spacing.md)
        try ViewSnapshot.verify(view, named: "huy-hieu-trang-thai", appearance: appearance,
                                size: CGSize(width: 260, height: 300))
    }

    // MARK: - Widget

    /// Widget cỡ vừa với dữ liệu mẫu cố định, giống ảnh 20-widget-vua của Bài 11 nhưng có cả nền tối.
    @Test(arguments: SnapshotAppearance.allCases)
    func mediumWidget(appearance: SnapshotAppearance) throws {
        let layout = JobSummaryWidgetLayout.medium
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: Self.now), now: Self.now)
        let view = JobSummaryWidgetView(summary: summary, layout: layout)
            .padding(16)   // lề mặc định của widget
            .frame(width: layout.size.width, height: layout.size.height)
            .background(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(24)
        try ViewSnapshot.verify(view, named: "widget-vua", appearance: appearance,
                                size: CGSize(width: layout.size.width + 48, height: layout.size.height + 48))
    }

    /// Widget tương tác (Bài 27): widget nhỏ có nút "Đã xem", và widget vừa sau khi đã bấm nút.
    @Test(arguments: SnapshotAppearance.allCases)
    func interactiveWidgets(appearance: SnapshotAppearance) throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: Self.now), now: Self.now)
        let failure = try #require(summary.latestFailure)
        func widget(_ layout: JobSummaryWidgetLayout, seenFailureID: String?) -> some View {
            JobSummaryWidgetView(summary: summary, layout: layout, seenFailureID: seenFailureID) { _ in
                Button {} label: { SeenButtonLabel(layout: layout) }
                    .buttonStyle(.plain)
            }
            .padding(16)
            .frame(width: layout.size.width, height: layout.size.height)
            .background(Color(uiColor: .systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        let view = HStack(alignment: .top, spacing: 16) {
            widget(.small, seenFailureID: nil)
            widget(.medium, seenFailureID: failure.id)
        }
        .padding(24)
        let small = JobSummaryWidgetLayout.small.size
        let medium = JobSummaryWidgetLayout.medium.size
        try ViewSnapshot.verify(view, named: "widget-tuong-tac", appearance: appearance,
                                size: CGSize(width: small.width + 16 + medium.width + 48, height: medium.height + 48))
    }

    // MARK: - Live Activity

    /// Live Activity của một job lỗi đã xong (đồng hồ đứng yên ở 1:35).
    @Test(arguments: SnapshotAppearance.allCases)
    func liveActivity(appearance: SnapshotAppearance) throws {
        let attributes = BuildActivityAttributes(jobID: "j-demo-107", runNumber: 107, jobName: "Chạy test")
        let start = Date(timeIntervalSince1970: 1_800_005_965)
        let state = BuildActivityAttributes.ContentState(
            phase: .failed, lastLine: "testSyncConflict() failed", startedAt: start, finishedAt: start.addingTimeInterval(95)
        )
        let view = BuildActivityLockScreenView(attributes: attributes, state: state)
            .padding(16)
            .frame(width: 364)
            .background(appearance == .dark ? Color.black.opacity(0.55) : Color.white.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // "Hình nền" màn hình khoá
            .background(LinearGradient(colors: [Color(red: 0.20, green: 0.25, blue: 0.45),
                                                Color(red: 0.45, green: 0.30, blue: 0.55)],
                                       startPoint: .top, endPoint: .bottom))
        try ViewSnapshot.verify(view, named: "live-activity", appearance: appearance,
                                size: CGSize(width: 412, height: 220))
    }

    // MARK: - Thống kê

    /// Mục Thống kê (Bài 16) với dữ liệu mẫu cố định: tỉ lệ thành công, thời gian trung bình, hai biểu đồ.
    @Test(arguments: SnapshotAppearance.allCases)
    func buildStats(appearance: SnapshotAppearance) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let stats = BuildStats(jobs: DemoCIServer.sampleJobs(now: Self.now), now: Self.now, calendar: calendar)
        #expect(!stats.isEmpty)
        // Ngoài List, Section xếp tiêu đề, nội dung, chú thích từ trên xuống như một VStack
        let view = VStack(alignment: .leading, spacing: Spacing.sm) {
            BuildStatsSection(stats: stats)
        }
        .padding(Spacing.md)
        try ViewSnapshot.verify(view, named: "thong-ke", appearance: appearance, size: CGSize(width: 390, height: 760))
    }
}
