import CIShared
import Foundation
import Observation

/// Kết quả một lần xác thực chủ máy (Face ID, Touch ID hoặc mật mã của iPhone).
public enum AuthenticationResult: Sendable, Equatable {
    case success
    /// Sai khuôn mặt, sai mật mã, hoặc người dùng bấm Huỷ.
    case failure
    /// iPhone không xác thực được: chưa đặt mật mã thì Face ID cũng không dùng được.
    case unavailable
}

/// Xác thực chủ máy. App dùng `BiometricAuthenticator` (LocalAuthentication), UI test và unit test
/// dùng `FakeAuthenticator`: Simulator trên CI chưa đăng ký khuôn mặt nên LAContext thật không qua được.
///
/// `Sendable`: `AppLock` chạy trên MainActor gọi sang authenticator, hàm `async` của nó chạy ngoài
/// main thread, nên authenticator phải an toàn khi dùng từ nhiều luồng.
public protocol AppAuthenticating: Sendable {
    /// - Parameter reason: lý do hiện trên hộp thoại nhập mật mã (và Touch ID).
    func authenticate(reason: String) async -> AuthenticationResult
}

/// Khoá app bằng Face ID: che nội dung khi rời app, mở lại thì phải xác thực.
///
/// RootView báo các lần đổi `scenePhase` vào đây:
/// - `.inactive` (kéo Trung tâm điều khiển, mở trình chuyển app): chỉ CHE nội dung. iOS chụp ảnh
///   màn hình app cho trình chuyển app, nên phải che TRƯỚC khi app vào nền.
/// - `.background` (đã rời hẳn app): KHOÁ. Quay lại phải bấm "Mở khoá".
/// - `.active`: bỏ lớp che; đang khoá thì vẫn khoá.
///
/// Chỉ khoá sau `.background`, không khoá sau `.inactive`: chính hộp thoại Face ID cũng làm app
/// thành `.inactive`, khoá ở đó thì mở khoá xong lại bị khoá, lặp mãi.
///
/// Không import SwiftUI: logic thuần, unit test chạy được cả bằng `swift test` trên Windows.
@MainActor
@Observable
public final class AppLock {
    /// Công tắc "Khoá bằng Face ID" trong Cài đặt (`UserDefaults.standard`).
    /// `nonisolated`: chỉ là chuỗi hằng (`Sendable`), đọc được từ mọi nơi, kể cả `@AppStorage(...)`
    /// trong View mà không phải lên MainActor.
    public nonisolated static let enabledKey = "security.appLock"

    /// Đang khoá: phải xác thực mới thấy lại nội dung.
    public private(set) var isLocked: Bool
    /// App không ở trạng thái `.active`: che nội dung (nhưng chưa chắc đã khoá).
    private(set) var isCovered = false
    /// Đang chờ người dùng xác thực (hộp thoại Face ID hoặc mật mã đang mở).
    public private(set) var isAuthenticating = false
    /// Lần mở khoá gần nhất không thành công: màn khoá hiện lời nhắc thử lại.
    public private(set) var lastAttemptFailed = false

    /// Che nội dung bằng màn khoá (hoặc lớp che khi app không `.active`).
    public var hidesContent: Bool {
        isLocked || isCovered
    }

    private let authenticator: any AppAuthenticating
    /// Đọc công tắc trong Cài đặt MỖI LẦN cần, nên bật/tắt trong Cài đặt có hiệu lực ngay.
    private let isEnabled: @MainActor () -> Bool

    public init(authenticator: any AppAuthenticating, isEnabled: @escaping @MainActor () -> Bool) {
        self.authenticator = authenticator
        self.isEnabled = isEnabled
        // Mở app khi công tắc đang bật: khoá ngay từ đầu, không lộ nội dung lúc khởi động.
        isLocked = isEnabled()
    }

    // MARK: - scenePhase

    public func sceneBecameInactive() {
        // Hộp thoại xác thực do chính app mở cũng làm app `.inactive`: không che chồng lên.
        guard isEnabled(), !isAuthenticating else { return }
        isCovered = true
    }

    public func sceneEnteredBackground() {
        guard isEnabled() else { return }
        isCovered = true
        isLocked = true
        lastAttemptFailed = false
    }

    public func sceneBecameActive() {
        isCovered = false
        // Công tắc đã tắt trong lúc đang khoá (hiếm, ví dụ xác thực bật công tắc bị huỷ vì
        // rời app): không bắt xác thực cho một chức năng đã tắt.
        if isLocked, !isEnabled() {
            isLocked = false
        }
    }

    // MARK: - Xác thực

    /// Nút "Mở khoá" trên màn khoá.
    public func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        guard isEnabled() else {
            isLocked = false
            return
        }
        isAuthenticating = true
        let result = await authenticator.authenticate(reason: String(localized: "Mở khoá để xem dữ liệu CI"))
        isAuthenticating = false

        switch result {
        case .success,
             // Không còn cách xác thực (người dùng đã xoá mật mã iPhone): mở luôn, nếu không
             // người dùng bị khoá ngoài app mãi mãi. iPhone không mật mã thì app cũng chẳng giữ được gì.
             .unavailable:
            isLocked = false
            lastAttemptFailed = false
        case .failure:
            lastAttemptFailed = true
        }
    }

    /// Vừa bật công tắc trong Cài đặt: xác thực một lần để chắc người bật là chủ máy và Face ID
    /// dùng được. Không thành công thì Cài đặt tắt công tắc lại.
    public func confirmEnabling() async -> AuthenticationResult {
        guard !isAuthenticating else { return .failure }
        isAuthenticating = true
        let result = await authenticator.authenticate(reason: String(localized: "Xác nhận khoá app bằng Face ID"))
        isAuthenticating = false
        return result
    }
}

/// Face ID giả cho UI test và unit test: trả lần lượt các kết quả trong `results`, hết thì lặp lại
/// kết quả cuối. App chọn bản này khi mở bằng `LaunchArgument.fakeBiometrics` (xem AppEnvironment).
///
/// `actor`: giữ trạng thái thay đổi được (đã trả tới kết quả nào) mà vẫn `Sendable`.
public actor FakeAuthenticator: AppAuthenticating {
    private let results: [AuthenticationResult]
    /// Số lần đã được gọi, để unit test kiểm tra.
    private(set) var attempts = 0

    public init(results: [AuthenticationResult]) {
        self.results = results.isEmpty ? [.failure] : results
    }

    public init(_ mode: FakeBiometrics) {
        switch mode {
        case .match:
            self.init(results: [.success])
        case .nomatch:
            self.init(results: [.failure])
        case .matchOnce:
            self.init(results: [.success, .failure])
        }
    }

    public func authenticate(reason: String) -> AuthenticationResult {
        let result = results[min(attempts, results.count - 1)]
        attempts += 1
        return result
    }
}
