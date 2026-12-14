import SwiftUI
import WidgetKit

/// `@main`: điểm khởi động của extension (giống `@main struct CIApp` của app).
///
/// Một extension chỉ có một `@main`. Có từ hai widget trở lên thì gom chúng vào một `WidgetBundle`:
/// widget màn hình chính của Bài 11 và Live Activity của Bài 14.
@main
struct CIAppWidgetBundle: WidgetBundle {
    var body: some Widget {
        JobSummaryWidget()
        BuildLiveActivity()
    }
}
