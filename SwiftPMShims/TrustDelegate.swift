import Foundation

// Chỉ dùng cho Package.swift (`swift test` trên Windows/Linux), KHÔNG nằm trong target Xcode.
//
// TrustDelegate thật (CIApp/Networking/TrustDelegate.swift) kiểm tra chứng chỉ HTTPS bằng
// Security, CryptoKit và `OSAllocatedUnfairLock`: chỉ có trên nền tảng Apple. Bản thay thế này
// giữ đúng những gì HTTPCIClient cần (init, `takeRejectedFingerprint`) để HTTPCIClient biên dịch
// và test được trên Windows. Phần tin cậy chứng chỉ (TOFU) vì vậy không chạy khi `swift test`.
// `formatFingerprint` là code thật, lấy từ CIApp/Networking/TrustDelegate+Fingerprint.swift.
final class TrustDelegate: NSObject, URLSessionDelegate, Sendable {
    let pinnedFingerprint: String?

    init(pinnedFingerprint: String?) {
        self.pinnedFingerprint = pinnedFingerprint
    }

    /// Không kiểm tra chứng chỉ thì không bao giờ có chứng chỉ bị từ chối.
    func takeRejectedFingerprint() -> String? { nil }
}
