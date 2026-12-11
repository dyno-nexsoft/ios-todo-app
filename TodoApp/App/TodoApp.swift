import SwiftData
import SwiftUI

/// Điểm khởi động của app.
///
/// `@main`: báo cho Swift biết đây là nơi chương trình bắt đầu chạy (mỗi app chỉ có một).
/// `App`: protocol mô tả app SwiftUI. `body` trả về các Scene (cửa sổ) của app.
@main
struct TodoApp: App {
    /// "Kho" SwiftData: quản lý file database và schema (danh sách các @Model).
    /// Tạo một lần lúc app khởi động rồi chia sẻ cho mọi View qua `.modelContainer(...)`.
    let container: ModelContainer

    /// `init` chạy một lần, trước khi giao diện đầu tiên hiện ra.
    init() {
        let arguments = ProcessInfo.processInfo.arguments
        // UI test chạy app với tham số "-ui-testing" → dùng bộ nhớ tạm,
        // mỗi lần test bắt đầu từ danh sách rỗng và không đụng dữ liệu thật.
        let isUITesting = arguments.contains("-ui-testing")
        do {
            let config = ModelConfiguration(isStoredInMemoryOnly: isUITesting)
            container = try ModelContainer(for: TodoItem.self, configurations: config)
        } catch {
            fatalError("Không tạo được ModelContainer: \(error)")
        }

        // "-seed-sample-data": có sẵn vài việc mẫu để chụp màn hình Thống kê, Cài đặt…
        if isUITesting, arguments.contains("-seed-sample-data") {
            SampleData.insert(into: container.mainContext)
        }
    }

    var body: some Scene {
        // WindowGroup: cửa sổ chính của app (trên iPad có thể mở nhiều cửa sổ cùng lúc).
        WindowGroup {
            RootView()
        }
        // Đặt container vào Environment: mọi View con dùng được @Query và @Environment(\.modelContext).
        .modelContainer(container)
    }
}
