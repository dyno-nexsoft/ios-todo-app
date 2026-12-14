import CIModels
import CIShared
import Foundation

// Logic thuần của App Intents (CIAppIntents.swift): chạy được `swift test` trên Windows.

/// Chuyển deep link từ App Intent sang giao diện của app.
///
/// Intent "Mở job lỗi gần nhất" chạy trong tiến trình của app nhưng không phải View, nên không
/// có `AppRouter` trong Environment. CIApp.swift đăng ký hàm mở link bằng router lúc khởi động;
/// intent chỉ việc gọi `open`. Nếu intent chạy trước khi app kịp đăng ký thì link được giữ lại
/// và mở ngay khi có hàm.
@MainActor
public enum IntentNavigator {
    private static var handler: ((DeepLink) -> Void)?
    private static var pending: DeepLink?

    public static func setHandler(_ open: @escaping (DeepLink) -> Void) {
        handler = open
        if let link = pending {
            pending = nil
            open(link)
        }
    }

    public static func open(_ link: DeepLink) {
        if let handler {
            handler(link)
        } else {
            pending = link
        }
    }

    /// Cho unit test: về trạng thái lúc app vừa chạy.
    public static func reset() {
        handler = nil
        pending = nil
    }
}

/// Câu trả lời của intent "Xem số job đang chạy" (Siri đọc, Shortcuts hiện ra).
public enum JobSummaryAnswer {
    public static func running(_ summary: JobSummary?) -> String {
        guard let summary else {
            return String(localized: "Chưa có dữ liệu. Hãy mở app CI để tải danh sách job.")
        }
        return String(localized: "Có \(summary.running) job đang chạy và \(summary.queued) job đang chờ.")
    }
}
