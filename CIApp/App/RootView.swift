import CIFeatures
import CIModels
import CIShared
import os
import SwiftUI

/// Khung chính: chưa chọn máy chủ thì hiện màn Kết nối, có rồi thì hiện 4 tab.
/// Cũng là nơi nhận deep link (`onOpenURL`), kết quả Spotlight và Handoff (`onContinueUserActivity`), chạy vòng
/// theo dõi job để gửi thông báo và cập nhật Live Activity, khoá app bằng Face ID khi rời app và lên
/// lịch làm mới nền khi app vào nền (`scenePhase`).
struct RootView: View {
    /// Lấy store từ Environment (đặt ở CIApp.swift bằng `.environment(store)`).
    @Environment(ServerStore.self) private var store

    /// Tab và màn hình đang mở của cửa sổ này (SceneRoot tạo, Bài 30). Nằm ngoài `.id` nên đổi API key
    /// xong vẫn ở lại tab Cài đặt.
    @Environment(AppRouter.self) private var router

    /// Khoá app bằng Face ID (đặt ở CIApp.swift bằng `.environment(lock)`).
    @Environment(AppLock.self) private var lock

    /// App đang được dùng (`.active`), đang bị che một phần (`.inactive`) hay đã vào nền (`.background`).
    @Environment(\.scenePhase) private var scenePhase

    /// Cùng khoá với `SettingsView`: đổi trong Cài đặt thì View này nhận giá trị mới ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Công tắc "Báo khi job xong" trong Cài đặt.
    ///
    /// Cùng khoá VÀ cùng object UserDefaults với SettingsView (ở đây là `.standard`, chỉ có một).
    /// `@AppStorage` chỉ nghe thay đổi trên ĐÚNG object nó được đưa: trước đây mỗi View tạo một
    /// `UserDefaults(suiteName:)` riêng, Cài đặt bật công tắc mà View này không hề biết, nên vòng
    /// theo dõi job không bao giờ chạy (CI không thấy banner nào).
    @AppStorage(JobNotifier.enabledKey) private var notifiesWhenFinished = false

    /// Công tắc "Live Activity khi build" trong Cài đặt (cùng khoá, cùng `UserDefaults.standard`).
    @AppStorage(BuildActivityAttributes.enabledKey) private var showsLiveActivity = false

    /// Analytics và Crashlytics (Bài 20), CIApp.swift đặt vào Environment.
    @Environment(\.telemetry) private var telemetry

    /// Cờ Remote Config (Bài 20): tải giá trị mới khi mở app, rồi đưa xuống các màn hình.
    @Environment(FeatureFlagStore.self) private var featureFlags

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
        // Đang khoá: VoiceOver không đọc nội dung bên dưới màn khoá.
        .accessibilityHidden(lock.hidesContent)
        // Màn khoá nằm ĐÈ lên nội dung thay vì thay thế nó: mở khoá xong vẫn ở đúng màn hình cũ,
        // các ViewModel bên dưới không bị tạo lại.
        .overlay {
            if lock.hidesContent {
                LockScreen()
            }
        }
        // Rời app thì che nội dung, vào hẳn nền thì khoá (xem AppLock). Công tắc tắt thì không làm gì.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                lock.sceneBecameActive()
            case .background:
                lock.sceneEnteredBackground()
                // Bài 23: xin iOS lần làm mới nền tới, ghi lại job đang thấy để lần đó so sánh
                AppRefresh.sceneEnteredBackground(store: store)
            case .inactive:
                lock.sceneBecameInactive()
            @unknown default:
                lock.sceneBecameInactive()
            }
        }
        // Cờ Remote Config cho mọi màn hình bên dưới (`@Environment(\.featureFlags)`), tải mới khi mở app.
        // Không có Firebase thì `refresh()` không làm gì, các cờ giữ giá trị mặc định.
        .environment(\.featureFlags, featureFlags.values)
        .task { await featureFlags.refresh() }
        // Analytics: vừa kết nối demo hay máy chủ thật (Bài 20). Không gửi địa chỉ máy chủ.
        .onChange(of: store.connection) { _, connection in
            switch connection {
            case .demo: telemetry.track(.serverConnected(.demo))
            case .server: telemetry.track(.serverConnected(.server))
            case .disconnected: break
            }
        }
        // Ép chế độ sáng/tối cho toàn bộ cây View bên dưới. `nil` = theo cài đặt của iPhone.
        .preferredColorScheme(appearance.colorScheme)
        // iOS mở app bằng một URL `ciapp://…` (link trong Safari, Shortcuts, `simctl openurl`).
        // Link lạ hoặc sai dạng thì `DeepLink(url:)` trả về nil và app bỏ qua.
        .onOpenURL { url in
            if let link = DeepLink(url: url) { router.open(link, isConnected: store.isConnected) }
        }
        // Người dùng chạm vào một job trong kết quả Spotlight (Bài 23): iOS mở app với một
        // NSUserActivity chứa id của mục, mà id đó chính là deep link của job. Loại activity
        // (`CSSearchableItemActionType`) lấy qua CoreSpotlightIndex.swift: file này không import
        // CoreSpotlight để tránh trùng tên giữa SwiftUI và framework khác.
        .onContinueUserActivity(JobSpotlight.openActivityType) { activity in
            openActivity(activity)
        }
        // Handoff từ máy khác (Bài 30): người dùng đang xem job trên iPhone, chạm biểu tượng app CI trên
        // iPad. Mỗi loại activity một `onContinueUserActivity`, nhưng cùng một đường mở (`openActivity`).
        .onContinueUserActivity(JobHandoff.activityType) { activity in
            openActivity(activity)
        }
        // UI test giả lập chạm vào kết quả Spotlight (XCTest không điều khiển được Spotlight) và nhận
        // Handoff (CI chỉ có một Simulator, không có máy thứ hai gửi sang)
        .task {
            if let id = AppEnvironment.spotlightJobIDForUITest {
                openActivity(JobSpotlight.activity(forJobID: id))
            }
            if let id = AppEnvironment.handoffJobIDForUITest {
                openActivity(JobActivity.handoffActivity(forJobID: id))
            }
        }
        // Đổi máy chủ: màn chi tiết đang mở thuộc máy chủ cũ, quay về danh sách
        .onChange(of: store.connectionID) { router.resetJobs() }
        // Đổi máy chủ hoặc ngắt kết nối (Bài 23): job của máy cũ không còn mở được, xoá khỏi Spotlight,
        // và quên "lần thấy" cũ để lần chạy nền không so job của hai máy với nhau.
        .onChange(of: store.connection) {
            CoreSpotlightIndex().removeAll()
            SeenJobsStore.standard.clear()
        }
        // Vừa bật "Báo khi job xong": quên "lần thấy" cũ, để không báo dồn các job đã xong trong lúc tắt.
        .onChange(of: notifiesWhenFinished) { _, isOn in
            if isOn { SeenJobsStore.standard.clear() }
        }
        // Theo dõi job để báo khi xong. `.task(id:)` huỷ vòng lặp cũ và chạy lại khi `id` đổi:
        // tắt/bật công tắc, đổi máy chủ, app vào nền hay trở lại. Ở nền thì việc báo do làm mới nền đảm
        // nhận (Bài 23, AppRefresh). Hai bên dùng chung "lần thấy" lưu trên máy (`SeenJobsStore`), nên
        // vòng lặp tạo lại vẫn biết job nào lần trước còn đang chạy, và không bên nào báo lại job bên kia đã báo.
        .task(id: watchID) {
            guard watchesJobs else { return }
            notificationLog.notice("Bắt đầu theo dõi job")
            await JobWatcher(api: store.api, notifier: JobNotifier(), seenJobs: .standard).run()
            notificationLog.notice("Ngừng theo dõi job")
        }
        // Cập nhật Live Activity của các build đang chạy (BuildView bắt đầu chúng). Cũng chạy lại khi
        // đổi máy chủ hay bật/tắt công tắc. Rời app thì ngừng: khi đó chỉ push từ máy chủ mới cập nhật được.
        .task(id: liveActivityWatchID) {
            guard showsLiveActivity, store.isConnected else { return }
            liveActivityLog.notice("Bắt đầu cập nhật Live Activity")
            await BuildActivityWatcher(api: store.api, activities: LiveBuildActivities()).run()
            liveActivityLog.notice("Ngừng cập nhật Live Activity")
        }
    }

    /// Có chạy vòng theo dõi job không: bật thông báo, đã kết nối, app không ở nền.
    private var watchesJobs: Bool {
        notifiesWhenFinished && store.isConnected && scenePhase != .background
    }

    /// Đổi khi máy chủ, công tắc thông báo hoặc việc app ở nền đổi (xem `.task(id:)` ở trên).
    private var watchID: String {
        "\(store.connectionID)-\(watchesJobs)"
    }

    /// Mở job của một activity (kết quả Spotlight, Handoff), qua đúng đường của deep link (`AppRouter.open`).
    private func openActivity(_ activity: NSUserActivity) {
        guard let link = JobActivity.deepLink(from: activity) else { return }
        router.open(link, isConnected: store.isConnected)
    }

    /// Đổi khi máy chủ hoặc công tắc Live Activity đổi.
    private var liveActivityWatchID: String {
        "\(store.connectionID)-\(showsLiveActivity && store.isConnected)"
    }

    private var tabs: some View {
        // `@Bindable`: lấy Binding (`$router.selectedTab`) từ object @Observable đọc qua Environment
        @Bindable var router = router
        // TabView(selection:): thanh tab ở đáy màn hình. Mỗi View con là một tab.
        return TabView(selection: $router.selectedTab) {
            // Bộ nhớ offline của máy chủ đang kết nối (Bài 15): danh sách hiện ngay khi mở app, xem được khi mất mạng
            JobsView(api: store.api, cache: store.offlineCache, telemetry: telemetry)
                // .tabItem: icon và chữ hiển thị trên thanh tab
                .tabItem { Label("Job", systemImage: "list.bullet.rectangle") }
                // .tag: giá trị ứng với tab này, phải cùng kiểu với `selectedTab`
                .tag(AppTab.jobs)

            BuildView(api: store.api, selectedTab: $router.selectedTab, telemetry: telemetry)
                .tabItem { Label("Build", systemImage: "hammer") }
                .tag(AppTab.build)

            StatusView(api: store.api)
                .tabItem { Label("Máy chủ", systemImage: "server.rack") }
                .tag(AppTab.status)

            SettingsView()
                .tabItem { Label("Cài đặt", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        // Analytics: mở tab nào (Bài 20). `initial: true`: tính cả tab mở sẵn lúc khởi động.
        .onChange(of: router.selectedTab, initial: true) { _, tab in
            telemetry.track(.tabOpened(tab))
        }
    }
}

#Preview {
    RootView()
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
        .environment(AppRouter())
        .environment(AppLock(authenticator: FakeAuthenticator(.match)) { false })
        .environment(TipStore())
        .environment(FeatureFlagStore(source: DefaultFeatureFlags()))
}
