import Foundation

/// `accessibilityIdentifier` của các phần tử UI test cần tìm.
///
/// Identifier là "tên nội bộ" cho test, không hiển thị và không bị dịch, nên test vẫn chạy đúng
/// khi đổi chữ hay đổi ngôn ngữ. Nằm trong CIShared để app và UI test dùng chung (xem LaunchArgument.swift).
public enum AccessibilityID {
    // Kết nối
    public static let addressField = "addressField"
    public static let connectButton = "connectButton"
    public static let connectError = "connectError"
    public static let demoButton = "demoButton"
    public static let scanQRButton = "scanQRButton"
    public static let pickQRPhotoButton = "pickQRPhotoButton"

    // Danh sách job
    public static let filterMenu = "filterMenu"
    /// Màn "Không có kết quả" khi tìm kiếm (Bài 17). Ô tìm kiếm thì tìm bằng `app.searchFields`.
    public static let noSearchResults = "noSearchResults"
    public static let errorRow = "errorRow"
    /// Dòng "Đang xem dữ liệu lưu lúc …" khi mất mạng (danh sách job và log).
    public static let offlineBanner = "offlineBanner"
    /// Một dòng job trong danh sách, ví dụ "job-j-demo-107".
    public static func job(_ id: String) -> String { "job-\(id)" }
    /// Cột chi tiết của split view (iPad, Bài 18) khi chưa chọn job nào: màn "Chọn một job".
    public static let noJobSelected = "noJobSelected"

    // Chi tiết job và log
    public static let jobState = "jobState"
    public static let jobActionsMenu = "jobActionsMenu"
    public static let retryButton = "retryButton"
    public static let cancelJobButton = "cancelJobButton"
    public static let confirmCancelButton = "confirmCancelButton"
    public static let openLogButton = "openLogButton"
    public static let logText = "logText"
    public static let followTailToggle = "followTailToggle"
    /// Mục "Log trực tiếp" của màn chi tiết job đang chạy (Bài 26): các dòng log, nút tạm dừng cuộn.
    public static let liveLogText = "liveLogText"
    public static let liveLogPauseButton = "liveLogPauseButton"
    /// Nút chia sẻ log thành file .txt và nút sao chép log (Bài 17).
    public static let shareLogButton = "shareLogButton"
    public static let copyLogButton = "copyLogButton"
    /// Mục "Tóm tắt bằng AI" (Bài 24): nút bắt đầu, dòng giải thích khi mô hình chưa dùng được,
    /// dòng "đang đọc log / đang tóm tắt", kết quả (tóm tắt) và nút tóm tắt lại.
    public static let aiSummaryButton = "aiSummaryButton"
    public static let aiSummaryUnavailable = "aiSummaryUnavailable"
    public static let aiSummaryProgress = "aiSummaryProgress"
    public static let aiSummaryResult = "aiSummaryResult"
    public static let aiSummaryAgainButton = "aiSummaryAgainButton"

    // Build
    public static let startBuildButton = "startBuildButton"
    /// Ô nhập của một tham số build, ví dụ "field-app".
    public static func field(_ name: String) -> String { "field-\(name)" }

    // Máy chủ: biểu đồ thống kê (Bài 16)
    public static let durationChart = "durationChart"
    public static let dailyChart = "dailyChart"

    // Cài đặt
    public static let notificationsToggle = "notificationsToggle"
    public static let liveActivityToggle = "liveActivityToggle"
    public static let appLockToggle = "appLockToggle"
    /// Lời báo dưới công tắc khi xác thực để bật khoá không thành công.
    public static let appLockFailed = "appLockFailed"
    public static let apiKeyField = "apiKeyField"
    public static let saveAPIKeyButton = "saveAPIKeyButton"
    public static let apiKeySaved = "apiKeySaved"
    public static let deleteAPIKeyButton = "deleteAPIKeyButton"
    /// Nút "Xong" trên thanh phía trên bàn phím (form Build).
    public static let keyboardDoneButton = "keyboardDoneButton"
    /// Dòng "Đang lọc: …" ở đầu danh sách job, và nút "Bỏ lọc" trong dòng đó.
    public static let activeFilterRow = "activeFilterRow"
    public static let clearFilterButton = "clearFilterButton"
    public static let disconnectButton = "disconnectButton"
    public static let confirmDisconnectButton = "confirmDisconnectButton"
    /// Dòng "Job đã lưu" trong Cài đặt (nhãn gồm cả con số).
    public static let offlineJobCount = "offlineJobCount"
    public static let clearOfflineDataButton = "clearOfflineDataButton"
    /// Công tắc "Gửi báo cáo lỗi ẩn danh" và dòng giải thích bên dưới (Bài 20).
    public static let crashReportsToggle = "crashReportsToggle"
    public static let crashReportsFooter = "crashReportsFooter"

    // Màn khoá (Face ID)
    public static let lockScreen = "lockScreen"
    public static let unlockButton = "unlockButton"
    public static let unlockFailed = "unlockFailed"
    // Ủng hộ tác giả (Cài đặt)
    /// Dòng mua một gói, ví dụ "tip-" + `TipProduct.small` (mã gói: TipProduct).
    public static func tip(_ productID: String) -> String { "tip-\(productID)" }
    public static let tipsUnavailable = "tipsUnavailable"
    public static let tipNotice = "tipNotice"
}
