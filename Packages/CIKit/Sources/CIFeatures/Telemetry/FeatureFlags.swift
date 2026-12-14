import Foundation
import Observation

// Bài 20: cờ tính năng (feature flag) đọc từ Firebase Remote Config.
//
// Remote Config cho đổi một vài giá trị của app từ Firebase Console, không cần phát hành bản mới.
// Mọi cờ đều có giá trị mặc định NGAY TRONG APP (`FeatureFlagValues.defaults`): không có Firebase,
// mất mạng, hay trên Console chưa tạo tham số thì app dùng giá trị mặc định.
//
// File này không import Firebase (chạy `swift test` trên Windows/Linux được). Bản đọc Remote Config
// thật nằm ở FirebaseTelemetry.swift.

/// Giá trị các cờ app đang dùng.
public struct FeatureFlagValues: Equatable, Sendable {
    /// Tên tham số trên Firebase Console (Remote Config). Đổi tên ở đây thì đổi cả trên Console.
    enum Key {
        static let statsEnabled = "stats_enabled"
        static let jobRefreshSeconds = "job_refresh_seconds"
    }

    /// Hiện mục "Thống kê" (biểu đồ, Bài 16) ở tab Máy chủ.
    public var statsEnabled = true
    /// Tab Job tự làm mới sau bao nhiêu giây. Mặc định 5 giây, như `AppConfig.Refresh.jobList`.
    var jobRefreshSeconds = 5

    /// Khoảng cho phép của `jobRefreshSeconds`: nhập nhầm 0 trên Console thì app không hỏi máy chủ
    /// liên tục, nhập 3600 thì danh sách không đứng yên cả giờ.
    static let jobRefreshRange = 2...60

    /// Giá trị mặc định trong app.
    public static let defaults = FeatureFlagValues()

    public init() {}

    /// Đọc từ Remote Config. `lookup` trả giá trị dạng chữ của một tham số, hoặc `nil` khi máy chủ
    /// chưa đặt. Giá trị đọc không được ("abc" cho một số) thì giữ mặc định.
    public init(lookup: (String) -> String?) {
        if let text = lookup(Key.statsEnabled), let value = Self.bool(from: text) {
            statsEnabled = value
        }
        if let text = lookup(Key.jobRefreshSeconds),
           let value = Int(text.trimmingCharacters(in: .whitespaces)) {
            jobRefreshSeconds = min(max(value, Self.jobRefreshRange.lowerBound), Self.jobRefreshRange.upperBound)
        }
    }

    /// Thời gian chờ giữa hai lần tự làm mới danh sách job.
    public var jobRefreshInterval: Duration { .seconds(jobRefreshSeconds) }

    /// Kiểu Boolean của Remote Config: nhận "true"/"false" (Console ghi như vậy), cả "1"/"0", "yes"/"no".
    public static func bool(from text: String) -> Bool? {
        switch text.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true", "1", "yes", "on": true
        case "false", "0", "no", "off": false
        default: nil
        }
    }
}

/// Nơi lấy cờ từ xa. App dùng `FirebaseFeatureFlags`; thiếu Firebase, UI test thì `DefaultFeatureFlags`.
///
/// `@MainActor`: chỉ `FeatureFlagStore` (chạy trên main thread) gọi vào.
@MainActor
public protocol FeatureFlags: AnyObject {
    /// Giá trị đang dùng (đã kích hoạt) của tham số `key` lấy từ máy chủ, dạng chữ.
    /// `nil` = máy chủ chưa đặt tham số này: app dùng giá trị mặc định của mình.
    func remoteValue(forKey key: String) -> String?
    /// Tải giá trị mới từ máy chủ rồi kích hoạt. Không ném lỗi: lỗi mạng thì giữ giá trị đang có.
    func refresh() async
}

/// Không có cờ từ xa: luôn dùng giá trị mặc định.
@MainActor
public final class DefaultFeatureFlags: FeatureFlags {
    public init() {}

    public func remoteValue(forKey _: String) -> String? { nil }
    public func refresh() async {}
}

/// Giữ giá trị các cờ cho cả app. `@Observable`: tải xong giá trị mới thì các View đang đọc vẽ lại.
@MainActor
@Observable
public final class FeatureFlagStore {
    public private(set) var values: FeatureFlagValues
    private let source: any FeatureFlags

    public init(source: any FeatureFlags) {
        self.source = source
        // Giá trị đã kích hoạt từ lần mở app trước (Remote Config lưu trên máy), hoặc mặc định
        values = FeatureFlagValues { source.remoteValue(forKey: $0) }
    }

    /// Gọi một lần khi app khởi động. Giá trị mới có hiệu lực ngay khi tải xong.
    public func refresh() async {
        await source.refresh()
        let source = source
        values = FeatureFlagValues { source.remoteValue(forKey: $0) }
    }
}
