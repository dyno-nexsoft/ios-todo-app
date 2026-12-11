import SwiftUI

/// Các tab của app. `Hashable` để dùng làm `tag` và `selection` của TabView.
enum AppTab: Hashable {
    case todos
    case stats
    case settings
}

/// Khung chính của app: 3 tab và chế độ màu người dùng chọn.
struct RootView: View {
    /// Cùng khoá với `SettingsView`: đổi trong Cài đặt thì View này nhận giá trị mới ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Tab đang chọn. Giữ trong State để sau này có thể chuyển tab bằng code (ví dụ từ deep link).
    @State private var selectedTab: AppTab = .todos

    var body: some View {
        // TabView(selection:): thanh tab ở đáy màn hình. Mỗi View con là một tab.
        TabView(selection: $selectedTab) {
            TodoListView()
                // .tabItem: icon và chữ hiển thị trên thanh tab
                .tabItem { Label("Việc cần làm", systemImage: "checklist") }
                // .tag: giá trị ứng với tab này, phải cùng kiểu với `selectedTab`
                .tag(AppTab.todos)

            StatsView()
                .tabItem { Label("Thống kê", systemImage: "chart.pie") }
                .tag(AppTab.stats)

            SettingsView()
                .tabItem { Label("Cài đặt", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        // Ép chế độ sáng/tối cho toàn bộ cây View bên dưới. `nil` = theo cài đặt của iPhone.
        .preferredColorScheme(appearance.colorScheme)
    }
}

#Preview {
    RootView()
        .modelContainer(for: TodoItem.self, inMemory: true)
}
