import CIModels
import CIWidgetUI
import SwiftUI
import WidgetKit

// Widget extension: một chương trình nhỏ, RIÊNG với app, được nhúng trong CIApp.app/PlugIns/.
// iOS chạy nó khi cần vẽ widget trên màn hình chính rồi tắt ngay, nên widget không tự cập nhật
// liên tục và không gọi mạng ở đây. Dữ liệu là bản tóm tắt app ghi vào App Group
// (xem JobSummaryStore.swift trong module CIModels và docs/widget-va-app-intents.md).

/// Một "khung hình" của widget: thời điểm hiển thị và dữ liệu lúc đó.
struct JobSummaryEntry: TimelineEntry, Sendable {
    let date: Date
    /// `nil` = chưa có dữ liệu.
    let summary: JobSummary?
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
        let summary = JobSummaryStore.appGroup()?.load()
        completion(JobSummaryEntry(date: .now, summary: summary ?? (context.isPreview ? Self.sample : nil)))
    }

    /// Dòng thời gian: một khung hình duy nhất, `.never` = không tự hỏi lại. App gọi
    /// `WidgetCenter.shared.reloadAllTimelines()` mỗi khi bản tóm tắt đổi (WidgetSummaryPublisher.swift).
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<JobSummaryEntry>) -> Void) {
        let entry = JobSummaryEntry(date: .now, summary: JobSummaryStore.appGroup()?.load())
        completion(Timeline(entries: [entry], policy: .never))
    }

    private static let sample = JobSummary(
        running: 1,
        queued: 1,
        latestFailure: .init(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: nil),
        updatedAt: .now)
}

/// Gắn phần riêng của widget vào view dùng chung: nền, link khi chạm, cỡ widget.
struct JobSummaryWidgetEntryView: View {
    let entry: JobSummaryEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        JobSummaryWidgetView(summary: entry.summary, layout: family == .systemMedium ? .medium : .small)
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
    var body: some WidgetConfiguration {
        // StaticConfiguration: widget không có tuỳ chọn cho người dùng chỉnh.
        StaticConfiguration(kind: "JobSummaryWidget", provider: JobSummaryProvider()) { entry in
            JobSummaryWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Job CI")
        .description("Số job đang chạy, đang chờ và job lỗi gần nhất.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
