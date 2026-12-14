import SwiftUI

/// Điểm khởi động của app.
///
/// `@main`: báo cho Swift biết đây là nơi chương trình bắt đầu chạy (mỗi app chỉ có một).
/// `App`: protocol mô tả app SwiftUI. `body` trả về các Scene (cửa sổ) của app.
@main
struct CIApp: App {
    /// Kho kết nối máy chủ, tạo MỘT lần khi app khởi động.
    /// `@State` giữ nó sống suốt vòng đời app (struct App có thể bị tạo lại nhiều lần).
    @State private var store = ServerStore.forLaunch()

    var body: some Scene {
        // WindowGroup: cửa sổ chính của app (trên iPad có thể mở nhiều cửa sổ cùng lúc).
        WindowGroup {
            RootView()
                // Đặt store vào Environment: mọi View con đọc được bằng @Environment(ServerStore.self)
                .environment(store)
        }
    }
}
