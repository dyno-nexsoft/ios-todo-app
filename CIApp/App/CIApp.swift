// BackgroundTasks: `.backgroundTask(.appRefresh(…))` bên dưới là của SwiftUI, nhưng gắn với lịch chạy nền
// của framework này (Bài 23). Import cả hai: kiểu dùng chung giữa hai framework chỉ thấy được khi file
// import đủ cả hai. File này không gõ tên kiểu nào của BackgroundTasks (`.appRefresh` do Swift tự suy ra
// kiểu), nên không có chỗ nào trùng tên với SwiftUI.
import BackgroundTasks
import CIFeatures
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
        // Thiếu GoogleService-Info.plist, đang UI test hay unit test thì Firebase tắt hẳn (xem docs/bai-20-firebase.md).
        let firebase = FirebaseTelemetry.start(isUITesting: AppEnvironment.isUITesting)
        telemetry = firebase.telemetry
        _featureFlags = State(initialValue: FeatureFlagStore(source: firebase.flags))

        let tipStore = TipStore()
        tipStore.listenForTransactions()
        _tipStore = State(initialValue: tipStore)
        // Bấm vào thông báo → mở deep link đi kèm (xem JobNotificationDelegate).
        // Đặt delegate ngay trong init: app đang tắt mà được mở lên vì người dùng bấm thông báo
        // thì iOS báo cú bấm đó ngay sau khi app khởi động xong.
        //
        // Bài 30: mỗi cửa sổ có router riêng (SceneRoot), nên link đi qua `IntentNavigator`, nơi cửa sổ
        // đang dùng đăng ký router của nó. Bấm thông báo lúc chưa có cửa sổ nào thì link được giữ lại tới
        // khi cửa sổ đầu tiên hiện ra. App Intent "Mở job lỗi gần nhất" (Siri, Shortcuts) đi cùng đường.
        notificationDelegate = JobNotificationDelegate { link in IntentNavigator.open(link) }
        UNUserNotificationCenter.current().delegate = notificationDelegate
    }

    var body: some Scene {
        // WindowGroup: cửa sổ chính của app (trên iPad có thể mở nhiều cửa sổ cùng lúc).
        WindowGroup {
            // Mỗi cửa sổ một SceneRoot: router và trạng thái lưu (`@SceneStorage`) riêng (Bài 30).
            SceneRoot()
                // Đặt store vào Environment: mọi View con đọc được bằng @Environment(ServerStore.self)
                .environment(store)
                .environment(lock)
                .environment(tipStore)
                .environment(featureFlags)
                .environment(\.telemetry, telemetry)
        }
        // Làm mới nền (Bài 23): iOS đánh thức app (kể cả khi app đã bị tắt) để chạy closure này, theo
        // lịch app xin bằng `BGTaskScheduler` (AppRefresh.schedule). Identifier phải có trong
        // `BGTaskSchedulerPermittedIdentifiers` của Config/CIApp-Info.plist.
        //
        // Swift 6: closure là `@Sendable` và KHÔNG chạy trên main actor (khác `.task` của View). Vì vậy
        // chỉ giữ `store` (class `@MainActor`, tự là Sendable) chứ không giữ `self`, rồi `await` sang
        // main actor bằng `AppRefresh.handle`. SwiftUI coi tác vụ xong khi closure trả về.
        .backgroundTask(.appRefresh(BackgroundRefresh.taskIdentifier)) { [store] in
            await AppRefresh.handle(store: store)
        }
    }
}
