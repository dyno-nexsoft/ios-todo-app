import CIFeatures
import CIModels
import CIShared
import Foundation

/// `NSUserActivity` của app (Bài 30): Handoff của màn chi tiết job, và đường mở chung cho mọi activity
/// iOS đưa vào app (Handoff, kết quả Spotlight).
///
/// Chỉ import Foundation (`NSUserActivity` thuộc Foundation): View gọi các hàm ở đây, không phải tự đọc
/// `userInfo`. Phần kiểm tra `userInfo` nằm ở JobHandoff.swift (module CIFeatures) và có unit test trên Windows.
enum JobActivity {
    /// Điền activity mà màn chi tiết job quảng bá (`.userActivity` trong JobDetailView). SwiftUI gọi hàm
    /// này mỗi khi cần bản mới (màn hiện ra, job đổi), rồi tự đặt activity làm "đang dùng" của cửa sổ.
    static func configure(_ activity: NSUserActivity, job: Job) {
        // Tiêu đề hiện ở máy kia và trong gợi ý của hệ thống. Chỉ số và tên job, giống kết quả Spotlight.
        activity.title = JobHandoff.title(for: job, displayName: job.displayName.map { String(localized: $0) })
        // Chỉ id job và phiên bản: KHÔNG bao giờ API key, địa chỉ máy chủ hay nội dung log
        activity.userInfo = JobHandoff.userInfo(forJobID: job.id)
        activity.requiredUserInfoKeys = JobHandoff.requiredUserInfoKeys
        activity.isEligibleForHandoff = true
        // Spotlight đã có chỉ mục riêng (Core Spotlight, Bài 23): không ghi thêm lần nữa bằng activity,
        // nếu không mỗi job xem qua sẽ hiện hai lần khi tìm. Cũng không gợi ý qua Siri.
        activity.isEligibleForSearch = false
        activity.isEligibleForPrediction = false
    }

    /// Deep link của một activity iOS đưa vào app: Handoff từ máy khác hoặc kết quả Spotlight.
    /// Cả hai đều ra `DeepLink.job`, rồi đi qua cùng `AppRouter.open` với link `ciapp://` và thông báo.
    /// Loại lạ hoặc dữ liệu hỏng thì `nil`: app bỏ qua.
    static func deepLink(from activity: NSUserActivity) -> DeepLink? {
        JobHandoff.deepLink(activityType: activity.activityType, userInfo: activity.userInfo)
            ?? JobSpotlight.deepLink(from: activity)
    }

    /// `NSUserActivity` giống hệt cái máy kia gửi sang khi người dùng chạm vào biểu tượng Handoff.
    /// Chỉ UI test dùng (`LaunchArgument.handoffJob`): CI chỉ có một Simulator, không có máy thứ hai.
    static func handoffActivity(forJobID id: String) -> NSUserActivity {
        let activity = NSUserActivity(activityType: JobHandoff.activityType)
        activity.userInfo = JobHandoff.userInfo(forJobID: id)
        return activity
    }
}
