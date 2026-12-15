import AppIntents
import CIShared
import SwiftUI
import WidgetKit

/// Nút "Job CI" trong Trung tâm điều khiển, màn hình khoá và nút Tác vụ (Bài 27). Xem docs/bai-27-widget-tuong-tac.md.
///
/// Control (iOS 18) là một loại widget mới: không có timeline hay giao diện tuỳ ý, chỉ một nút
/// (`ControlWidgetButton`) hoặc một công tắc (`ControlWidgetToggle`) với biểu tượng và chữ. iOS tự vẽ nó.
/// Bấm nút thì iOS chạy `OpenJobsIntent`: mở app ở tab Job.
///
/// App chạy từ iOS 17, nên kiểu này gắn `@available(iOS 18, *)` và được thêm vào `CIAppWidgetBundle` trong
/// `if #available(iOS 18, *)`. Trên iOS 17 extension vẫn chạy, chỉ không có control.
@available(iOS 18, *)
struct OpenJobsControl: ControlWidget {
    /// Tên loại control. Đổi tên thì nút người dùng đã thêm vào Trung tâm điều khiển sẽ mất.
    static let kind = AppIdentifiers.openJobsControl

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenJobsIntent()) {
                Label("Job CI", systemImage: "hammer.fill")
            }
        }
        // Tên và mô tả hiện trong danh sách control khi người dùng thêm nút
        .displayName("Mở job CI")
        .description("Mở app CI ở tab Job.")
    }
}
