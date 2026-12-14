import CIFeatures
import CIModels
import Foundation
import WidgetKit

/// Ghi bản tóm tắt job vào App Group rồi bảo widget vẽ lại.
///
/// Widget không tự chạy liên tục: iOS gọi `TimelineProvider` của widget khi cần, rồi giữ nguyên
/// hình đã vẽ. `WidgetCenter.shared.reloadAllTimelines()` báo iOS "dữ liệu đã đổi, hỏi lại đi".
/// Chỉ gọi khi bản tóm tắt thật sự đổi (xem `JobSummary.shouldReplace`), vì app tải lại danh
/// sách mỗi 5 giây.
///
/// Nằm trong target app (WidgetKit chỉ có trên nền tảng Apple).
@MainActor
struct WidgetSummaryPublisher: JobSummaryPublishing {
    func publish(_ summary: JobSummary) {
        guard let store = JobSummaryStore.appGroup(), store.save(summary) else { return }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
