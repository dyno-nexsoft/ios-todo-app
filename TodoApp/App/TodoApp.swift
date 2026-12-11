import SwiftData
import SwiftUI

@main
struct TodoApp: App {
    let container: ModelContainer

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
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
