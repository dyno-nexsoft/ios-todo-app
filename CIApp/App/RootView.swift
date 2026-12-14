import os
import SwiftUI

/// Khung chính: chưa chọn máy chủ thì hiện màn Kết nối, có rồi thì hiện 4 tab.
/// Cũng là nơi nhận deep link (`onOpenURL`) và chạy vòng theo dõi job để gửi thông báo.
struct RootView: View {
    /// Lấy store từ Environment (đặt ở CIApp.swift bằng `.environment(store)`).
    @Environment(ServerStore.self) private var store

    /// Tab và màn hình đang mở. Nằm ngoài `.id` nên đổi API key xong vẫn ở lại tab Cài đặt.
    @Environment(AppRouter.self) private var router

    /// Cùng khoá với `SettingsView`: đổi trong Cài đặt thì View này nhận giá trị mới ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Công tắc "Báo khi job xong" trong Cài đặt.
    ///
    /// Cùng khoá VÀ cùng object UserDefaults với SettingsView (ở đây là `.standard`, chỉ có một).
    /// `@AppStorage` chỉ nghe thay đổi trên ĐÚNG object nó được đưa: trước đây mỗi View tạo một
    /// `UserDefaults(suiteName:)` riêng, Cài đặt bật công tắc mà View này không hề biết, nên vòng
    /// theo dõi job không bao giờ chạy (CI không thấy banner nào).
    @AppStorage(JobNotifier.enabledKey) private var notifiesWhenFinished = false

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
        // iOS mở app bằng một URL `ciapp://…` (link trong Safari, Shortcuts, `simctl openurl`).
        // Link lạ hoặc sai dạng thì `DeepLink(url:)` trả về nil và app bỏ qua.
        .onOpenURL { url in
            if let link = DeepLink(url: url) { router.open(link) }
        }
        // Đổi máy chủ: màn chi tiết đang mở thuộc máy chủ cũ, quay về danh sách
        .onChange(of: store.connectionID) { router.resetJobs() }
        // Theo dõi job để báo khi xong. `.task(id:)` huỷ vòng lặp cũ và chạy lại khi `id` đổi:
        // tắt/bật công tắc, đổi máy chủ. Rời app (iOS tạm dừng app) thì vòng lặp cũng ngừng.
        .task(id: watchID) {
            guard notifiesWhenFinished, store.isConnected else { return }
            notificationLog.notice("Bắt đầu theo dõi job")
            await JobWatcher(api: store.api, notifier: JobNotifier()).run()
            notificationLog.notice("Ngừng theo dõi job")
        }
    }

    /// Đổi khi máy chủ hoặc công tắc thông báo đổi (xem `.task(id:)` ở trên).
    private var watchID: String {
        "\(store.connectionID)-\(notifiesWhenFinished && store.isConnected)"
    }

    private var tabs: some View {
        // `@Bindable`: lấy Binding (`$router.selectedTab`) từ object @Observable đọc qua Environment
        @Bindable var router = router
        // TabView(selection:): thanh tab ở đáy màn hình. Mỗi View con là một tab.
        return TabView(selection: $router.selectedTab) {
            JobsView(api: store.api)
                // .tabItem: icon và chữ hiển thị trên thanh tab
                .tabItem { Label("Job", systemImage: "list.bullet.rectangle") }
                // .tag: giá trị ứng với tab này, phải cùng kiểu với `selectedTab`
                .tag(AppTab.jobs)

            BuildView(api: store.api, selectedTab: $router.selectedTab)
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
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
        .environment(AppRouter())
}
