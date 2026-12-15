// Bài 20: bản gọi Firebase thật của `AnalyticsTracking`, `CrashReporting` và `FeatureFlags`.
// Chỉ có trên Apple, và chỉ target app có Firebase (project.yml): Firebase iOS SDK không có cho
// Windows/Linux, nên không đưa vào package CIKit.
//
// `@_implementationOnly import`: Firebase là chi tiết bên trong file này, không lộ ra ngoài module CIApp.
// Lý do thực tế: unit test (`@testable import CIApp`) không khai báo Firebase. Với `import` thường
// (kể cả `internal import`), trình biên dịch BẮT BUỘC tìm thấy mọi module Firebase khi biên dịch target
// test, thiếu thì lỗi "missing required module". Với `@_implementationOnly`, nó chỉ thử nạp, không thấy
// cũng không sao (xem `getTransitiveLoadingBehavior` trong mã nguồn Swift, lib/Serialization).
// Điều kiện để an toàn: KHÔNG kiểu nào của Firebase nằm trong thuộc tính lưu trữ hay chữ ký hàm của
// file này, chỉ dùng bên trong thân hàm. Swift sẽ cảnh báo "using '@_implementationOnly' without
// enabling library evolution": cảnh báo đó nói về trường hợp vi phạm điều kiện trên.
//
// File này cố ý KHÔNG import SwiftUI: SwiftUI có nhiều tên kiểu phổ biến (`Transaction`, `Animation`,
// `Text`…), import chung với framework khác dễ bị trùng tên. Kiểu nào có thể trùng thì ghi rõ module.
import CIFeatures
import CIShared
@_implementationOnly import FirebaseAnalytics
@_implementationOnly import FirebaseCore
@_implementationOnly import FirebaseCrashlytics
@_implementationOnly import FirebaseRemoteConfig
import Foundation
import os

/// Khởi động Firebase lúc mở app.
enum FirebaseTelemetry {
    /// Tên file cấu hình tải từ Firebase Console. CI ghi file này từ GitHub Secret (không commit, vì
    /// repo public), rồi bước "Chép GoogleService-Info.plist" trong project.yml chép vào app.
    static let configFileName = "GoogleService-Info"

    /// Log của app (xem bằng Console.app hoặc `log show` trên Simulator). Chỉ ghi bật hay tắt, không ghi khoá.
    /// Ghi rõ `os.Logger`: file này import cả các module Firebase, tránh trùng tên kiểu giữa các framework.
    private static let log = os.Logger(subsystem: AppIdentifiers.logSubsystem, category: "firebase")

    /// Dịch vụ đã khởi động. Gọi MỘT lần trong `CIApp.init()`, trước khi dựng giao diện.
    @MainActor
    static func start(
        isUITesting: Bool,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundle: Bundle = .main
    ) -> (telemetry: Telemetry, flags: any FeatureFlags) {
        let hasConfigFile = bundle.path(forResource: configFileName, ofType: "plist") != nil
        let decision = TelemetrySetup.decide(
            hasConfigFile: hasConfigFile,
            isUITesting: isUITesting,
            isUnitTestHost: TelemetrySetup.isUnitTestHost(environment: environment)
        )
        switch decision {
        case .off(let reason):
            log.notice("Firebase tắt: \(String(describing: reason), privacy: .public)")
            return (.disabled, DefaultFeatureFlags())
        case .firebase:
            break
        }

        // Đọc GoogleService-Info.plist trong app. Không có file mà vẫn gọi thì Firebase làm app crash,
        // nên mới phải kiểm tra ở trên.
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        let telemetry = Telemetry(
            analytics: FirebaseAnalyticsTracker(),
            crashes: FirebaseCrashReporter(),
            isFirebaseEnabled: true
        )
        // Áp dụng công tắc trong Cài đặt. Crashlytics nhớ giá trị này và dùng từ lần mở app sau.
        telemetry.setCollectionEnabled(TelemetryConsent.isGranted())
        log.notice("Firebase đã bật")
        return (telemetry, FirebaseFeatureFlags())
    }
}

/// Firebase Analytics. `Analytics` có hàm tĩnh, SDK tự xếp hàng và gửi ở luồng nền.
struct FirebaseAnalyticsTracker: AnalyticsTracking {
    func track(_ event: AnalyticsEvent) {
        guard TelemetryConsent.isGranted() else { return }
        // Firebase nhận `[String: Any]?`; không có tham số thì gửi nil
        let parameters: [String: Any]? = event.parameters.isEmpty ? nil : event.parameters
        Analytics.logEvent(event.name, parameters: parameters)
    }

    func setCollectionEnabled(_ enabled: Bool) {
        // Có hiệu lực ngay và được nhớ qua các lần mở app
        Analytics.setAnalyticsCollectionEnabled(enabled)
    }
}

/// Firebase Crashlytics. Crash thật thì Crashlytics tự bắt và gửi ở lần mở app sau.
struct FirebaseCrashReporter: CrashReporting {
    func log(_ message: String) {
        guard TelemetryConsent.isGranted() else { return }
        Crashlytics.crashlytics().log(message)
    }

    func record(_ report: NonFatalReport) {
        guard TelemetryConsent.isGranted() else { return }
        Crashlytics.crashlytics().record(error: report.nsError)
    }

    func setCollectionEnabled(_ enabled: Bool) {
        // Crashlytics: "The value does not apply until the next run of the app". Trong lần chạy này,
        // `log` và `record` ở trên tự kiểm tra công tắc nên tắt là ngừng gửi ngay.
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(enabled)
    }
}

/// Firebase Remote Config.
///
/// Không giữ `RemoteConfig` trong thuộc tính: lớp này của Firebase viết bằng Objective-C, không khai báo
/// `Sendable`. Mỗi lần dùng lấy lại bản dùng chung bằng `RemoteConfig.remoteConfig()`.
@MainActor
final class FirebaseFeatureFlags: FeatureFlags {
    init() {
        let settings = RemoteConfigSettings()
        // Bao lâu mới hỏi lại máy chủ. Bản Debug hỏi mỗi lần mở app để thử cờ cho nhanh. Bản phát hành
        // mỗi giờ một lần (Firebase mặc định 12 giờ, và giới hạn số lần hỏi nếu hỏi quá dày).
        #if DEBUG
        settings.minimumFetchInterval = 0
        #else
        settings.minimumFetchInterval = 3600
        #endif
        RemoteConfig.remoteConfig().configSettings = settings
    }

    func remoteValue(forKey key: String) -> String? {
        let value = RemoteConfig.remoteConfig().configValue(forKey: key)
        // Chỉ lấy giá trị máy chủ gửi về. Mặc định nằm trong `FeatureFlagValues`, không đặt trong Firebase.
        return value.source == .remote ? value.stringValue : nil
    }

    func refresh() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            // Bản dùng completion handler thay cho `try await fetchAndActivate()`: gọi hàm async của
            // một object không Sendable từ main actor thì Swift 6 báo lỗi "sending … risks causing data
            // races". `@Sendable`: closure không thuộc main actor, Firebase gọi nó ở luồng nào cũng được.
            // Lỗi (mất mạng, hỏi quá dày) thì bỏ qua: giữ giá trị đang có.
            RemoteConfig.remoteConfig().fetchAndActivate(completionHandler: { @Sendable _, _ in
                continuation.resume()
            })
        }
    }
}
