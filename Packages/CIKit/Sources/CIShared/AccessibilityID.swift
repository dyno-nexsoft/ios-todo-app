import Foundation

/// `accessibilityIdentifier` của các phần tử UI test cần tìm.
///
/// Identifier là "tên nội bộ" cho test, không hiển thị và không bị dịch, nên test vẫn chạy đúng
/// khi đổi chữ hay đổi ngôn ngữ. Nằm trong Shared/ để app và UI test dùng chung (xem LaunchArgument.swift).
enum AccessibilityID {
    // Kết nối
    static let addressField = "addressField"
    static let connectButton = "connectButton"
    static let connectError = "connectError"
    static let demoButton = "demoButton"
    static let scanQRButton = "scanQRButton"
    static let pickQRPhotoButton = "pickQRPhotoButton"

    // Danh sách job
    static let filterMenu = "filterMenu"
    /// Màn "Không có kết quả" khi tìm kiếm (Bài 17). Ô tìm kiếm thì tìm bằng `app.searchFields`.
    static let noSearchResults = "noSearchResults"
    static let errorRow = "errorRow"
    /// Dòng "Đang xem dữ liệu lưu lúc …" khi mất mạng (danh sách job và log).
    static let offlineBanner = "offlineBanner"
    /// Một dòng job trong danh sách, ví dụ "job-j-demo-107".
    static func job(_ id: String) -> String { "job-\(id)" }
    /// Cột chi tiết của split view (iPad, Bài 18) khi chưa chọn job nào: màn "Chọn một job".
    static let noJobSelected = "noJobSelected"

    // Chi tiết job và log
    static let jobState = "jobState"
    static let jobActionsMenu = "jobActionsMenu"
    static let retryButton = "retryButton"
    static let cancelJobButton = "cancelJobButton"
    static let confirmCancelButton = "confirmCancelButton"
    static let openLogButton = "openLogButton"
    static let logText = "logText"
    static let followTailToggle = "followTailToggle"
    /// Nút chia sẻ log thành file .txt và nút sao chép log (Bài 17).
    static let shareLogButton = "shareLogButton"
    static let copyLogButton = "copyLogButton"
    /// Mục "Tóm tắt bằng AI" (Bài 24): nút bắt đầu, dòng giải thích khi mô hình chưa dùng được,
    /// dòng "đang đọc log / đang tóm tắt", kết quả (tóm tắt) và nút tóm tắt lại.
    static let aiSummaryButton = "aiSummaryButton"
    static let aiSummaryUnavailable = "aiSummaryUnavailable"
    static let aiSummaryProgress = "aiSummaryProgress"
    static let aiSummaryResult = "aiSummaryResult"
    static let aiSummaryAgainButton = "aiSummaryAgainButton"

    // Build
    static let startBuildButton = "startBuildButton"
    /// Ô nhập của một tham số build, ví dụ "field-app".
    static func field(_ name: String) -> String { "field-\(name)" }

    // Máy chủ: biểu đồ thống kê (Bài 16)
    static let durationChart = "durationChart"
    static let dailyChart = "dailyChart"

    // Cài đặt
    static let notificationsToggle = "notificationsToggle"
    static let liveActivityToggle = "liveActivityToggle"
    static let appLockToggle = "appLockToggle"
    /// Lời báo dưới công tắc khi xác thực để bật khoá không thành công.
    static let appLockFailed = "appLockFailed"
    static let apiKeyField = "apiKeyField"
    static let saveAPIKeyButton = "saveAPIKeyButton"
    static let apiKeySaved = "apiKeySaved"
    static let deleteAPIKeyButton = "deleteAPIKeyButton"
    static let disconnectButton = "disconnectButton"
    static let confirmDisconnectButton = "confirmDisconnectButton"
    /// Dòng "Job đã lưu" trong Cài đặt (nhãn gồm cả con số).
    static let offlineJobCount = "offlineJobCount"
    static let clearOfflineDataButton = "clearOfflineDataButton"
    /// Công tắc "Gửi báo cáo lỗi ẩn danh" và dòng giải thích bên dưới (Bài 20).
    static let crashReportsToggle = "crashReportsToggle"
    static let crashReportsFooter = "crashReportsFooter"

    // Màn khoá (Face ID)
    static let lockScreen = "lockScreen"
    static let unlockButton = "unlockButton"
    static let unlockFailed = "unlockFailed"
    // Ủng hộ tác giả (Cài đặt)
    /// Dòng mua một gói, ví dụ "tip-io.github.dynonexsoft.ciapp.tip.small" (mã gói: TipProduct).
    static func tip(_ productID: String) -> String { "tip-\(productID)" }
    static let tipsUnavailable = "tipsUnavailable"
    static let tipNotice = "tipNotice"
}
