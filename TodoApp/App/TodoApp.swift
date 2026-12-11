import SwiftData
import SwiftUI

@main
struct TodoApp: App {
    let container: ModelContainer

    init() {
        // UI test chạy app với tham số "-ui-testing" → dùng bộ nhớ tạm,
        // mỗi lần test bắt đầu từ danh sách rỗng và không đụng dữ liệu thật.
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        do {
            let config = ModelConfiguration(isStoredInMemoryOnly: isUITesting)
            container = try ModelContainer(for: TodoItem.self, configurations: config)
        } catch {
            fatalError("Không tạo được ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            TodoListView()
        }
        .modelContainer(container)
    }
}
