import CIShared
import Foundation

/// Đọc và ghi `JobSummary` trong UserDefaults. App ghi, widget và App Intents đọc.
///
/// App và widget extension là hai chương trình riêng, mỗi bên có "hộp cát" (sandbox) riêng:
/// `UserDefaults.standard` của app thì widget không đọc được. App Group là một vùng chung mà
/// mọi target cùng khai báo entitlement `com.apple.security.application-groups` với cùng một tên
/// (xem Config/*.entitlements) đều đọc ghi được.
///
/// Logic thuần: unit test truyền UserDefaults riêng vào, chạy được cả trên Windows.
public struct JobSummaryStore {
    /// Tên App Group, phải trùng trong Config/CIApp.entitlements và Config/CIAppWidget.entitlements.
    static let appGroupID = AppIdentifiers.appGroup
    /// Khoá trong UserDefaults. Đổi cấu trúc `JobSummary` thì đổi số phiên bản ở đây.
    public static let key = "widget.jobSummary.v1"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Kho trong App Group. `nil` khi hệ thống không cho mở (hiếm: tên App Group rỗng hay sai).
    ///
    /// Lưu ý: app cài bằng Sideloadly với Apple ID miễn phí có thể không được cấp App Group thật.
    /// Khi đó mỗi bên đọc ghi kho RIÊNG của mình: app vẫn chạy bình thường, còn widget không thấy
    /// dữ liệu và hiện "Chưa có dữ liệu" (xem docs/bai-11-widget-va-app-intents.md).
    public static func appGroup() -> JobSummaryStore? {
        UserDefaults(suiteName: appGroupID).map(JobSummaryStore.init(defaults:))
    }

    public func load() -> JobSummary? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return JobSummary.decoded(from: data)
    }

    /// Ghi bản tóm tắt nếu cần (xem `JobSummary.shouldReplace`).
    /// - Returns: `true` nếu đã ghi, khi đó app bảo widget vẽ lại.
    @discardableResult
    public func save(_ summary: JobSummary) -> Bool {
        guard summary.shouldReplace(load()), let data = try? summary.encoded() else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }

    public func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
