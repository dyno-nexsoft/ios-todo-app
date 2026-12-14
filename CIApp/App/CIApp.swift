import SwiftUI
import UserNotifications

/// Điểm khởi động của app.
///
/// `@main`: báo cho Swift biết đây là nơi chương trình bắt đầu chạy (mỗi app chỉ có một).
/// `App`: protocol mô tả app SwiftUI. `body` trả về các Scene (cửa sổ) của app.
@main
struct CIApp: App {
    /// Kho kết nối máy chủ, tạo MỘT lần khi app khởi động.
    /// `@State` giữ nó sống suốt vòng đời app (struct App có thể bị tạo lại nhiều lần).
    @State private var store = ServerStore.forLaunch()
    /// Tab và màn hình đang mở. Deep link và thông báo đổi nó để mở đúng màn hình.
    @State private var router: AppRouter
    /// Khoá app bằng Face ID. Khai báo SAU `store`: khi UI test, `ServerStore.forLaunch()` xoá công tắc
    /// trước, rồi `AppLock` mới đọc nó (luôn tắt khi bắt đầu test). Cùng `UserDefaults.standard` với
    /// `@AppStorage` của Cài đặt: chỉ một object, nên bật công tắc là `AppLock` đọc được ngay.
    @State private var lock = AppLock(authenticator: AppEnvironment.authenticator) {
        UserDefaults.standard.bool(forKey: AppLock.enabledKey)
    }

    /// Mục "Ủng hộ tác giả" (mua trong app). Tạo ngay khi khởi động để kịp nghe các giao dịch
    /// hoàn tất ngoài app (xem `TipStore.listenForTransactions()`).
    @State private var tipStore: TipStore

    /// iOS chỉ giữ tham chiếu YẾU (weak) tới delegate, nên app phải tự giữ nó.
    private let notificationDelegate: JobNotificationDelegate

    /// Firebase Analytics và Crashlytics (Bài 20). Không có Firebase thì là bản không làm gì.
    private let telemetry: Telemetry
    /// Cờ Remote Config (Bài 20). RootView tải giá trị mới khi mở app.
    @State private var featureFlags: FeatureFlagStore

    init() {
        // Firebase khởi động TRƯỚC mọi thứ khác, để Crashlytics bắt được cả crash lúc khởi động.
        // Thiếu GoogleService-Info.plist, đang UI test hay unit test thì Firebase tắt hẳn (xem docs/firebase.md).
        let firebase = FirebaseTelemetry.start(isUITesting: AppEnvironment.isUITesting)
        telemetry = firebase.telemetry
        _featureFlags = State(initialValue: FeatureFlagStore(source: firebase.flags))

        let router = AppRouter(selectedTab: AppEnvironment.initialTab)
        _router = State(initialValue: router)
        let tipStore = TipStore()
        tipStore.listenForTransactions()
        _tipStore = State(initialValue: tipStore)
        // Bấm vào thông báo → mở deep link đi kèm (xem JobNotificationDelegate).
        // Đặt delegate ngay trong init: app đang tắt mà được mở lên vì người dùng bấm thông báo
        // thì iOS báo cú bấm đó ngay sau khi app khởi động xong.
        notificationDelegate = JobNotificationDelegate { link in router.open(link) }
        UNUserNotificationCenter.current().delegate = notificationDelegate
        // App Intent "Mở job lỗi gần nhất" (Siri, Shortcuts) mở màn hình qua cùng router.
        IntentNavigator.setHandler { link in router.open(link) }
    }

    var body: some Scene {
        // WindowGroup: cửa sổ chính của app (trên iPad có thể mở nhiều cửa sổ cùng lúc).
        WindowGroup {
            RootView()
                // Đặt store vào Environment: mọi View con đọc được bằng @Environment(ServerStore.self)
                .environment(store)
                .environment(router)
                .environment(lock)
                .environment(tipStore)
                .environment(featureFlags)
                .environment(\.telemetry, telemetry)
        }
    }
}
