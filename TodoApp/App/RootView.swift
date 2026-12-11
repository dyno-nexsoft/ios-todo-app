import SwiftUI

enum AppTab: Hashable {
    case todos
    case stats
    case settings
}

/// Khung chính của app: 3 tab và chế độ màu người dùng chọn.
struct RootView: View {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @State private var selectedTab: AppTab = .todos

    var body: some View {
        TabView(selection: $selectedTab) {
            TodoListView()
                .tabItem { Label("Việc cần làm", systemImage: "checklist") }
                .tag(AppTab.todos)

            StatsView()
                .tabItem { Label("Thống kê", systemImage: "chart.pie") }
                .tag(AppTab.stats)

            SettingsView()
                .tabItem { Label("Cài đặt", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}

#Preview {
    RootView()
        .modelContainer(for: TodoItem.self, inMemory: true)
}
