import CIModels
import CIShared
import Foundation

/// Handoff của màn chi tiết job (Bài 30): đang xem job #105 trên iPhone thì iPad (cùng Apple ID) hiện
/// biểu tượng app CI, chạm vào là iPad mở đúng job #105.
///
/// Màn chi tiết quảng bá một `NSUserActivity` loại `activityType` (`.userActivity` trong JobDetailView),
/// máy kia nhận bằng `.onContinueUserActivity` rồi mở job qua `AppRouter.open`, cùng đường với deep link
/// và Spotlight. Ở đây chỉ có phần thuần: `userInfo` ↔ deep link. `NSUserActivity` không có trên Windows
/// nên phần dựng activity nằm ở CIApp/Handoff/JobActivity.swift.
///
/// `userInfo` đi qua Bluetooth và iCloud sang máy khác, nên chỉ chứa **id của job** và số phiên bản:
/// không có API key, địa chỉ máy chủ, log hay tên người tạo job. Máy nhận phải đang kết nối cùng máy chủ
/// thì mới mở được job (máy chủ khác thì màn chi tiết báo không tìm thấy job).
public enum JobHandoff {
    /// Loại activity. Phải có trong `NSUserActivityTypes` của Config/CIApp-Info.plist, nếu không iOS
    /// không biết app nào nhận nó trên máy kia.
    public static let activityType = "io.github.dynonexsoft.ciapp.view-job"

    /// Phiên bản của `userInfo`. Hai máy có thể chạy hai bản app khác nhau: máy nhận chỉ mở activity
    /// có phiên bản nó hiểu, gặp bản lạ thì bỏ qua.
    public static let version = 1

    enum Key {
        static let jobID = "jobID"
        static let version = "version"
    }

    /// Khoá bắt buộc: thiếu một khoá thì iOS không gửi activity sang máy kia.
    public static let requiredUserInfoKeys: Set<String> = [Key.jobID, Key.version]

    /// Giới hạn độ dài id nhận từ máy khác (dữ liệu ngoài, không tin hẳn).
    static let maximumJobIDLength = 200

    /// `userInfo` của activity khi đang xem job này. Chỉ dùng kiểu của property list (chuỗi, số):
    /// iOS chỉ chuyển được các kiểu đó sang máy khác.
    public static func userInfo(forJobID id: String) -> [AnyHashable: Any] {
        [Key.jobID: id, Key.version: version]
    }

    /// Tiêu đề của activity, giống tiêu đề kết quả Spotlight: "#105 · Chạy test".
    /// - Parameter displayName: tên dễ đọc theo ngôn ngữ của app, `nil` = tên action.
    public static func title(for job: Job, displayName: String?) -> String {
        [job.runNumber.map { "#\($0)" }, displayName ?? job.title]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    /// Deep link của activity nhận được. `nil` khi không phải activity Handoff của app, khác phiên bản,
    /// hoặc id không hợp lệ: app bỏ qua chứ không mở màn hình sai.
    public static func deepLink(activityType: String, userInfo: [AnyHashable: Any]?) -> DeepLink? {
        guard activityType == Self.activityType,
              let userInfo,
              let version = userInfo[Key.version] as? Int, version == Self.version,
              let id = userInfo[Key.jobID] as? String,
              !id.isEmpty, id.count <= maximumJobIDLength,
              !id.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { return nil }
        return .job(id: id)
    }
}
