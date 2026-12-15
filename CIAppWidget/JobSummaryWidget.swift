import AppIntents
import CIModels
import CIWidgetUI
import SwiftUI
import WidgetKit

// Widget extension: một chương trình nhỏ, RIÊNG với app, được nhúng trong CIApp.app/PlugIns/.
// iOS chạy nó khi cần vẽ widget trên màn hình chính rồi tắt ngay, nên widget không tự cập nhật
// liên tục và không gọi mạng ở đây. Dữ liệu là bản tóm tắt app ghi vào App Group
// (xem JobSummaryStore.swift trong module CIModels và docs/bai-11-widget-va-app-intents.md).

/// Một "khung hình" của widget: thời điểm hiển thị và dữ liệu lúc đó.
struct JobSummaryEntry: TimelineEntry, Sendable {
    let date: Date
    /// `nil` = chưa có dữ liệu.
    let summary: JobSummary?
    /// Id job lỗi người dùng đã bấm "Đã xem" trên widget (Bài 27, xem MarkFailureSeenIntent.swift).
    var seenFailureID: String?
}

/// Cung cấp các khung hình cho widget.
///
/// Swift 6: các hàm của `TimelineProvider` không gắn actor; hàm `completion` là `@Sendable`.
/// Ở đây mọi việc chạy đồng bộ (đọc UserDefaults) rồi gọi `completion` ngay, không có Task
/// hay dữ liệu dùng chung giữa các luồng.
struct JobSummaryProvider: TimelineProvider {
    /// Hình mẫu khi iOS chưa có dữ liệu thật (lúc vừa thêm widget, hiện ở dạng mờ).
    func placeholder(in context: Context) -> JobSummaryEntry {
        JobSummaryEntry(date: .now, summary: Self.sample)
    }

    /// Hình hiện trong bộ chọn widget. Chưa có dữ liệu thật thì dùng dữ liệu mẫu cho dễ hình dung.
    func getSnapshot(in context: Context, completion: @escaping @Sendable (JobSummaryEntry) -> Void) {
        guard let summary = JobSummaryStore.appGroup()?.load() else {
            completion(JobSummaryEntry(date: .now, summary: context.isPreview ? Self.sample : nil))
            return
        }
        completion(JobSummaryEntry(date: .now, summary: summary, seenFailureID: SeenFailureStore.appGroup()?.load()))
    }

    /// Dòng thời gian: một khung hình duy nhất, `.never` = không tự hỏi lại. App gọi
    /// `WidgetCenter.shared.reloadAllTimelines()` mỗi khi bản tóm tắt đổi (WidgetSummaryPublisher.swift).
    /// Bấm nút "Đã xem" (Bài 27): iOS chạy MarkFailureSeenIntent rồi tự gọi lại hàm này, nên khung hình mới
    /// đọc được id vừa ghi.
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<JobSummaryEntry>) -> Void) {
        let entry = JobSummaryEntry(
            date: .now,
            summary: JobSummaryStore.appGroup()?.load(),
            seenFailureID: SeenFailureStore.appGroup()?.load()
        )
        completion(Timeline(entries: [entry], policy: .never))
    }

    private static let sample = JobSummary(
        running: 1,
        queued: 1,
        latestFailure: .init(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: nil),
        updatedAt: .now
    )
}

/// Gắn phần riêng của widget vào view dùng chung: nền, link khi chạm, cỡ widget, nút "Đã xem".
struct JobSummaryWidgetEntryView: View {
    let entry: JobSummaryEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let layout: JobSummaryWidgetLayout = family == .systemMedium ? .medium : .small
        JobSummaryWidgetView(summary: entry.summary, layout: layout, seenFailureID: entry.seenFailureID) { failure in
            // Widget tương tác (Bài 27, iOS 17): bấm nút thì iOS chạy intent trong tiến trình của widget,
            // KHÔNG mở app và không dùng `widgetURL`. Chạm vào chỗ khác của widget vẫn mở app như cũ.
            Button(intent: MarkFailureSeenIntent(jobID: failure.id)) {
                SeenButtonLabel(layout: layout)
            }
            // Kiểu mặc định của nút trong widget tô nền theo màu nhấn; `.plain` giữ đúng hình của SeenButtonLabel
            .buttonStyle(.plain)
        }
        // Từ iOS 17 widget phải khai báo nền bằng containerBackground (iOS tự bỏ nền khi cần,
        // ví dụ ở màn hình khoá hay chế độ StandBy).
        .containerBackground(.background, for: .widget)
        // Chạm vào widget: iOS mở app bằng URL này (deep link của Bài 9).
        .widgetURL(JobSummary.link(for: entry.summary).url)
    }
}

/// Widget màn hình chính. Điểm khởi động (`@main`) của extension là `CIAppWidgetBundle`, gom widget này
/// với Live Activity của Bài 14.
struct JobSummaryWidget: Widget {
    /// Tên loại widget. Đổi tên thì widget người dùng đã thêm lên màn hình chính sẽ mất.
    static let kind = "JobSummaryWidget"

    var body: some WidgetConfiguration {
        // StaticConfiguration: widget không có tuỳ chọn cho người dùng chỉnh.
        StaticConfiguration(kind: Self.kind, provider: JobSummaryProvider()) { entry in
            JobSummaryWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Job CI")
        .description("Số job đang chạy, đang chờ và job lỗi gần nhất.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
