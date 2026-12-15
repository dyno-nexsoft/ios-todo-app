import SwiftUI
import WidgetKit

/// `@main`: điểm khởi động của extension (giống `@main struct CIApp` của app).
///
/// Một extension chỉ có một `@main`. Có từ hai widget trở lên thì gom chúng vào một `WidgetBundle`:
/// widget màn hình chính của Bài 11, Live Activity của Bài 14 và nút Trung tâm điều khiển của Bài 27.
@main
struct CIAppWidgetBundle: WidgetBundle {
    var body: some Widget {
        JobSummaryWidget()
        BuildLiveActivity()
        // Control chỉ có từ iOS 18, app chạy từ iOS 17: `if #available` thay vì gắn cả bundle lên iOS 18.
        if #available(iOS 18, *) {
            OpenJobsControl()
        }
    }
}
