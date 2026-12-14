import SwiftUI

/// Các tab của app. `Hashable` để dùng làm `tag` và `selection` của TabView.
/// `String`: UI test chọn tab mở sẵn bằng tên, ví dụ "-tab build".
enum AppTab: String, Hashable {
    case jobs
    case build
    case status
    case settings
}

/// Khung chính: chưa chọn máy chủ thì hiện màn Kết nối, có rồi thì hiện 4 tab.
struct RootView: View {
    /// Lấy store từ Environment (đặt ở CIApp.swift bằng `.environment(store)`).
    @Environment(ServerStore.self) private var store

    /// Cùng khoá với `SettingsView`: đổi trong Cài đặt thì View này nhận giá trị mới ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Tab đang chọn. Giữ ở đây (ngoài `.id`) nên đổi API key xong vẫn ở lại tab Cài đặt.
    @State private var selectedTab: AppTab = AppEnvironment.initialTab

    var body: some View {
        Group {
            if store.isConnected {
                tabs
                    // Đổi máy chủ / API key → `connectionID` đổi → SwiftUI coi đây là View MỚI,
                    // dựng lại mọi tab (và ViewModel bên trong) với client mới.
                    .id(store.connectionID)
            } else {
                ConnectView()
            }
        }
        // Ép chế độ sáng/tối cho toàn bộ cây View bên dưới. `nil` = theo cài đặt của iPhone.
        .preferredColorScheme(appearance.colorScheme)
    }

    private var tabs: some View {
        // TabView(selection:): thanh tab ở đáy màn hình. Mỗi View con là một tab.
        TabView(selection: $selectedTab) {
            JobsView(api: store.api)
                // .tabItem: icon và chữ hiển thị trên thanh tab
                .tabItem { Label("Job", systemImage: "list.bullet.rectangle") }
                // .tag: giá trị ứng với tab này, phải cùng kiểu với `selectedTab`
                .tag(AppTab.jobs)

            BuildView(api: store.api, selectedTab: $selectedTab)
                .tabItem { Label("Build", systemImage: "hammer") }
                .tag(AppTab.build)

            StatusView(api: store.api)
                .tabItem { Label("Máy chủ", systemImage: "server.rack") }
                .tag(AppTab.status)

            SettingsView()
                .tabItem { Label("Cài đặt", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }
}

#Preview {
    RootView()
        .environment(ServerStore.forLaunch(arguments: ["-ui-testing", "-demo"]))
}
