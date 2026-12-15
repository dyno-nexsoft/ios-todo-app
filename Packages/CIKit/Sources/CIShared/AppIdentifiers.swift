/// Mọi định danh của app (Bundle ID và các tên ghép từ nó) ở MỘT chỗ.
///
/// iOS dùng nhiều tên định danh dạng tên miền đảo ngược, và mỗi tên phải khớp từng ký tự với nơi khai báo
/// khác: App Group trong entitlements, tên tác vụ nền và loại activity trong Info.plist, mã gói ủng hộ trong
/// `Config/Products.storekit` và App Store Connect. Tất cả ghép từ `app` ở dưới, nên đổi Bundle ID chỉ cần sửa:
///
/// 1. `app` trong file này;
/// 2. `APP_BUNDLE_ID` trong project.yml (Info.plist và entitlements đọc qua biến build `$(…)`);
/// 3. các file không hiểu biến build: `Config/Products.storekit`, `fastlane/`, `ci/push-demo.apns`,
///    `APP_BUNDLE_ID` của `.github/workflows/ci.yml`.
///
/// Sót chỗ nào thì test `AppIdentifierUsageTests` (quét repo) chỉ ra đúng file đó. Xem docs/kien-truc.md.
public enum AppIdentifiers {
    /// Bundle ID của app. Phải trùng `APP_BUNDLE_ID` trong project.yml.
    public static let app = "io.github.dynonexsoft.ciapp"

    /// Widget extension: Apple bắt buộc Bundle ID của extension bắt đầu bằng Bundle ID của app.
    public static let widget = app + ".widget"

    /// App Group dùng chung giữa app và widget (Bài 11). Trùng `APP_GROUP_ID` trong project.yml.
    public static let appGroup = "group." + app

    /// Tác vụ làm mới nền (Bài 23), trong `BGTaskSchedulerPermittedIdentifiers` của Info.plist.
    public static let backgroundRefreshTask = app + ".refresh"

    /// Loại activity của Handoff (Bài 30), trong `NSUserActivityTypes` của Info.plist.
    public static let viewJobActivity = app + ".view-job"

    /// Control "Mở job CI" trong Trung tâm điều khiển (Bài 27). Đổi tên thì nút người dùng đã thêm sẽ mất.
    public static let openJobsControl = app + ".OpenJobsControl"

    /// Mã một gói "Ủng hộ tác giả" (Bài 13), ví dụ `tipProduct("small")`.
    public static func tipProduct(_ size: String) -> String {
        app + ".tip." + size
    }

    /// `subsystem` của `os.Logger`: lọc log của app trong Console.app hoặc `log show` (CI dùng để in log thông báo).
    public static let logSubsystem = app
}
