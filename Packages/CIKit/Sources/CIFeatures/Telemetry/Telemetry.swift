import CINetworking
import CIShared
import Foundation

// Bài 20: lớp trừu tượng cho Firebase Analytics và Crashlytics.
//
// File này KHÔNG import Firebase, nên chạy được `swift test` trên Windows/Linux. Bản gọi Firebase thật
// nằm ở FirebaseTelemetry.swift (chỉ có trên Apple). Khi không có Firebase (người khác clone repo nên
// không có file cấu hình, hoặc đang chạy UI test) thì app dùng `NoOpTelemetry`: gọi vào không làm gì.
//
// Cách dùng giống `any CIAPI`: ViewModel nhận `Telemetry` qua init (mặc định `.disabled`), View đọc
// từ Environment (`@Environment(\.telemetry)`). Unit test truyền bản ghi lại để kiểm tra.

// MARK: - Analytics

/// Sự kiện gửi lên Firebase Analytics.
///
/// Chỉ có tên chung và tham số lấy từ danh sách cố định: KHÔNG gửi địa chỉ máy chủ, API key, tên job,
/// tên nhánh hay log. Muốn đo thêm gì thì thêm `case` ở đây, đừng gửi chuỗi tự do.
public enum AnalyticsEvent: Equatable, Sendable {
    /// Mở một tab.
    case tabOpened(AppTab)
    /// Gửi yêu cầu build thành công.
    case buildStarted
    /// Vừa kết nối: máy chủ giả lập (demo) hay máy chủ thật. Không kèm địa chỉ.
    case serverConnected(ServerKind)

    public enum ServerKind: String, Sendable {
        case demo
        case server
    }

    /// Tên sự kiện. Quy định của Analytics: chữ, số và "_", bắt đầu bằng chữ, tối đa 40 ký tự,
    /// không bắt đầu bằng "firebase_", "google_" hay "ga_" (dành cho Firebase).
    public var name: String {
        switch self {
        case .tabOpened: "tab_opened"
        case .buildStarted: "build_started"
        case .serverConnected: "server_connected"
        }
    }

    /// Tham số của sự kiện. Giá trị cũng chỉ lấy từ các enum của app.
    public var parameters: [String: String] {
        switch self {
        case .tabOpened(let tab): ["tab": tab.rawValue]
        case .buildStarted: [:]
        case .serverConnected(let kind): ["kind": kind.rawValue]
        }
    }

    /// Dòng breadcrumb cho Crashlytics, ví dụ "tab_opened tab=jobs": đọc báo cáo crash là biết
    /// người dùng vừa làm gì trước đó.
    var breadcrumb: String {
        let pairs = parameters.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        return ([name] + pairs).joined(separator: " ")
    }
}

/// Nơi nhận sự kiện Analytics. App dùng `FirebaseAnalyticsTracker`, thiếu Firebase thì `NoOpTelemetry`.
///
/// `Sendable`: bản Firebase không có trạng thái riêng (SDK tự lo việc gửi ở luồng nền), nên gọi
/// được từ bất kỳ đâu, và `Telemetry` đặt được vào Environment của SwiftUI.
public protocol AnalyticsTracking: Sendable {
    func track(_ event: AnalyticsEvent)
    /// Bật/tắt thu thập (công tắc "Gửi báo cáo lỗi ẩn danh" trong Cài đặt).
    func setCollectionEnabled(_ enabled: Bool)
}

// MARK: - Crashlytics

/// Nơi nhận báo cáo lỗi. App dùng `FirebaseCrashReporter`, thiếu Firebase thì `NoOpTelemetry`.
///
/// Crash thật (app bị tắt đột ngột) thì Crashlytics tự bắt, không cần gọi gì. Protocol này cho hai việc
/// app chủ động làm: ghi breadcrumb, và báo lỗi KHÔNG làm app crash (non-fatal).
public protocol CrashReporting: Sendable {
    /// Breadcrumb: một dòng log gửi kèm báo cáo lỗi tiếp theo. Không ghi dữ liệu cá nhân vào đây.
    func log(_ message: String)
    /// Lỗi không làm app crash, ví dụ không tải được danh sách job nhiều lần liền.
    func record(_ report: NonFatalReport)
    /// Bật/tắt thu thập (cùng công tắc với Analytics).
    func setCollectionEnabled(_ enabled: Bool)
}

/// Một lỗi non-fatal gửi lên Crashlytics, đã bỏ hết thông tin có thể lộ dữ liệu.
public struct NonFatalReport: Equatable, Sendable {
    /// Nơi xảy ra lỗi, chọn từ `Context`.
    public let context: String
    /// Loại lỗi, ví dụ "CIError.transport" (không kết nối được) hay "NSURLErrorDomain".
    let domain: String
    /// Mã lỗi trong loại đó: mã HTTP với "CIError.server" (ví dụ 500), mã của Apple với lỗi hệ thống.
    public let code: Int
    /// Bị lỗi bao nhiêu lần liền tới lúc báo.
    let consecutiveFailures: Int

    /// Nơi xảy ra lỗi. Chuỗi cố định để gom nhóm trên Crashlytics.
    public enum Context {
        public static let jobList = "job_list"
    }

    /// Chỉ giữ loại lỗi và mã lỗi của `error`. `userInfo` và câu mô tả của lỗi gốc bị bỏ:
    /// `URLError` chứa địa chỉ máy chủ, lỗi máy chủ trả về chứa câu chữ tự do.
    public init(_ error: any Error, context: String, consecutiveFailures: Int) {
        if let ciError = error as? CIError {
            let kind = Self.kind(of: ciError)
            domain = kind.domain
            code = kind.code
        } else {
            let nsError = error as NSError
            domain = nsError.domain
            code = nsError.code
        }
        self.context = context
        self.consecutiveFailures = consecutiveFailures
    }

    /// Lỗi của app (`CIError`): tên loại lỗi làm domain, mã HTTP làm code khi máy chủ trả lỗi.
    /// Câu chữ đi kèm (lỗi mạng, lỗi máy chủ) và dấu vân tay chứng chỉ thì bỏ.
    private static func kind(of error: CIError) -> (domain: String, code: Int) {
        switch error {
        case .invalidServerURL: ("CIError.invalidServerURL", 0)
        case .noServerConfigured: ("CIError.noServerConfigured", 0)
        case .missingAPIKey: ("CIError.missingAPIKey", 0)
        case .untrustedCertificate: ("CIError.untrustedCertificate", 0)
        case .server(let status, _, _): ("CIError.server", status)
        case .transport: ("CIError.transport", 0)
        case .decoding: ("CIError.decoding", 0)
        case .streamingUnsupported: ("CIError.streamingUnsupported", 0)
        }
    }

    /// Lỗi gửi lên Crashlytics. Crashlytics nhóm theo domain + code, hiện `userInfo` trong báo cáo.
    public var nsError: NSError {
        NSError(domain: domain, code: code, userInfo: [
            "context": context,
            "consecutive_failures": consecutiveFailures,
        ])
    }
}

/// Đếm số lần lỗi liền nhau, để chỉ báo non-fatal khi lỗi LẶP LẠI (một lần mất mạng thì bình thường).
///
/// Báo đúng MỘT lần mỗi chuỗi lỗi, lúc chạm ngưỡng: tab Job tự làm mới mỗi 5 giây, mất mạng một giờ
/// là 720 lần lỗi, gửi hết thì vừa tốn pin vừa ngập Crashlytics.
struct FailureStreak: Equatable, Sendable {
    let threshold: Int
    private(set) var count = 0

    init(threshold: Int = 3) {
        self.threshold = max(1, threshold)
    }

    /// Thêm một lần lỗi. Trả `true` khi vừa chạm ngưỡng: lúc nên báo.
    mutating func recordFailure() -> Bool {
        count += 1
        return count == threshold
    }

    /// Thành công: bắt đầu đếm lại từ đầu.
    mutating func recordSuccess() {
        count = 0
    }
}

// MARK: - Gộp lại

/// Analytics và Crashlytics gộp làm một để tiêm vào app (Environment, init của ViewModel).
public struct Telemetry: Sendable {
    public let analytics: any AnalyticsTracking
    public let crashes: any CrashReporting
    /// Firebase đang chạy (có file cấu hình và không phải UI test). Cài đặt dùng để giải thích công tắc.
    public let isFirebaseEnabled: Bool

    public init(analytics: any AnalyticsTracking, crashes: any CrashReporting, isFirebaseEnabled: Bool) {
        self.analytics = analytics
        self.crashes = crashes
        self.isFirebaseEnabled = isFirebaseEnabled
    }

    /// Không gửi gì: thiếu Firebase, UI test, Preview, unit test cũ.
    public static let disabled = Telemetry(analytics: NoOpTelemetry(), crashes: NoOpTelemetry(), isFirebaseEnabled: false)

    /// Gửi sự kiện lên Analytics, đồng thời ghi breadcrumb cho Crashlytics.
    public func track(_ event: AnalyticsEvent) {
        analytics.track(event)
        crashes.log(event.breadcrumb)
    }

    public func record(_ report: NonFatalReport) {
        crashes.record(report)
    }

    public func setCollectionEnabled(_ enabled: Bool) {
        analytics.setCollectionEnabled(enabled)
        crashes.setCollectionEnabled(enabled)
    }
}

/// Bản không làm gì.
struct NoOpTelemetry: AnalyticsTracking, CrashReporting {
    func track(_: AnalyticsEvent) {}
    func log(_: String) {}
    func record(_: NonFatalReport) {}
    func setCollectionEnabled(_: Bool) {}
}

// MARK: - Bật hay tắt

/// Công tắc "Gửi báo cáo lỗi ẩn danh" trong Cài đặt.
public enum TelemetryConsent {
    /// Khoá trong `UserDefaults.standard` (cùng khoá với `@AppStorage` của Cài đặt).
    public static let enabledKey = "telemetry.sendsReports"
    /// Chưa từng bật thì coi như TẮT: App Store (Guideline 5.1.1(ii)) yêu cầu người dùng đồng ý trước khi
    /// app thu thập dữ liệu, kể cả ẩn danh. Người dùng tự bật công tắc trong Cài đặt.
    public static let defaultValue = false

    public static func isGranted(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? defaultValue
    }
}

/// Quyết định lúc khởi động: dùng Firebase thật hay bản không làm gì.
public enum TelemetrySetup {
    public enum Decision: Equatable, Sendable {
        case firebase
        case off(Reason)
    }

    public enum Reason: Equatable, Sendable {
        /// UI test: không làm bẩn số liệu thật, không chờ mạng.
        case uiTesting
        /// Unit test: CIAppTests chạy BÊN TRONG app (app là "host"), nên app cũng khởi động.
        case unitTesting
        /// Thiếu GoogleService-Info.plist: người khác clone repo, PR từ fork, build không có secret.
        case missingConfigFile
    }

    public static func decide(hasConfigFile: Bool, isUITesting: Bool, isUnitTestHost: Bool) -> Decision {
        // Xét test trước: máy CI CÓ file cấu hình (từ GitHub Secret) mà vẫn phải tắt.
        if isUITesting { return .off(.uiTesting) }
        if isUnitTestHost { return .off(.unitTesting) }
        return hasConfigFile ? .firebase : .off(.missingConfigFile)
    }

    /// Biến môi trường Xcode đặt cho app khi app làm host của unit test (XCTest, Swift Testing).
    /// App mở bình thường và app trong UI test (tiến trình riêng) không có các biến này.
    static let unitTestEnvironmentKeys = ["XCTestConfigurationFilePath", "XCTestBundlePath", "XCTestSessionIdentifier"]

    public static func isUnitTestHost(environment: [String: String]) -> Bool {
        unitTestEnvironmentKeys.contains { environment[$0] != nil }
    }
}
