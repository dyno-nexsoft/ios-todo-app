import CIFeatures
import Foundation
import LocalAuthentication

/// Xác thực chủ máy bằng framework LocalAuthentication: Face ID (hoặc Touch ID), tự lùi về mật mã
/// của iPhone khi không nhận ra khuôn mặt hay người dùng bấm "Nhập mật mã".
///
/// `.deviceOwnerAuthentication` (không phải `...WithBiometrics`): có lùi về mật mã, nên người dùng
/// không bị khoá ngoài app khi Face ID tạm không dùng được (đeo khẩu trang, sai quá nhiều lần).
///
/// Swift 6 và concurrency:
/// - `LAContext` KHÔNG `Sendable`. Mỗi lần gọi tạo một `LAContext` MỚI làm biến cục bộ và chỉ dùng
///   trong hàm này, nên nó không bao giờ đi qua ranh giới giữa các actor. Giữ nó làm thuộc tính
///   của một class `@MainActor` rồi gọi hàm `async` của nó là lỗi biên dịch "sending ... risks
///   causing data races".
/// - Dùng bản `async` của `evaluatePolicy`, KHÔNG dùng bản có closure `reply:`. iOS gọi closure đó
///   trên một luồng riêng; viết closure trong View (@MainActor), Swift 6 suy ra closure cũng là
///   `@MainActor`, kiểm tra lúc chạy thấy sai luồng và crash (lỗi hay gặp trên diễn đàn Apple).
/// - `struct` không gắn actor, giống `JobNotifier`: hàm `async` chạy ngoài main thread, nơi gọi
///   (`AppLock`, @MainActor) chỉ nhận về `AuthenticationResult` là kiểu `Sendable`.
struct BiometricAuthenticator: AppAuthenticating {
    func authenticate(reason: String) async -> AuthenticationResult {
        let context = LAContext()
        // Hỏi trước: iPhone chưa đặt mật mã thì không có cách nào xác thực chủ máy.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            return .unavailable
        }
        do {
            // Lần đầu dùng Face ID, iOS hỏi quyền kèm câu NSFaceIDUsageDescription (Config/CIApp-Info.plist).
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            return success ? .success : .failure
        } catch let error as LAError where error.code == .passcodeNotSet {
            return .unavailable
        } catch {
            // Sai, bấm Huỷ, hoặc iOS huỷ vì người dùng rời app giữa chừng
            return .failure
        }
    }
}
