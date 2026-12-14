import Foundation

// Bản thật (Security, CryptoKit, `OSAllocatedUnfairLock` của os) chỉ có trên nền tảng Apple. Trên
// Windows/Linux (`swift test`), nhánh `#else` ở cuối file thay bằng bản rút gọn để HTTPCIClient vẫn
// biên dịch và test được. App iOS luôn dùng bản thật.
#if canImport(Security) && canImport(CryptoKit)
import CryptoKit
import os
import Security

/// Xử lý chứng chỉ HTTPS theo kiểu "tin cậy lần đầu" (TOFU, Trust On First Use),
/// giống cách SSH hỏi "Are you sure you want to continue connecting?".
///
/// - Chứng chỉ hợp lệ theo iOS (do CA công khai cấp): dùng bình thường.
/// - Chứng chỉ tự ký: chỉ chấp nhận nếu dấu vân tay SHA-256 TRÙNG với dấu vân tay người dùng
///   đã xác nhận trước đó (`pinnedFingerprint`). Nếu không, huỷ kết nối và ghi lại dấu vân tay
///   để UI hỏi người dùng: "Bạn có tin cậy chứng chỉ có dấu vân tay ... không?".
///
/// Tuyệt đối không "chấp nhận mọi chứng chỉ": làm vậy thì ai trong cùng mạng Wi-Fi cũng có thể
/// giả làm máy chủ và đọc được API key.
final class TrustDelegate: NSObject, URLSessionDelegate, Sendable {
    let pinnedFingerprint: String?

    /// Dấu vân tay của chứng chỉ vừa bị từ chối. Khoá (lock) vì delegate chạy trên thread nền.
    private let rejectedFingerprint = OSAllocatedUnfairLock<String?>(initialState: nil)

    init(pinnedFingerprint: String?) {
        self.pinnedFingerprint = pinnedFingerprint
    }

    /// Lấy rồi xoá dấu vân tay vừa bị từ chối (nếu có).
    func takeRejectedFingerprint() -> String? {
        rejectedFingerprint.withLock { value in
            defer { value = nil }
            return value
        }
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust
        else {
            return (.performDefaultHandling, nil)
        }

        // 1. iOS tự tin cậy được (chứng chỉ thật) → để iOS xử lý như mọi app khác.
        if SecTrustEvaluateWithError(trust, nil) {
            return (.performDefaultHandling, nil)
        }

        // 2. Chứng chỉ tự ký: so dấu vân tay với cái người dùng đã đồng ý.
        guard let fingerprint = Self.fingerprint(of: trust) else {
            return (.cancelAuthenticationChallenge, nil)
        }
        if let pinnedFingerprint, fingerprint == pinnedFingerprint {
            return (.useCredential, URLCredential(trust: trust))
        }

        // 3. Chưa tin cậy: từ chối, ghi lại để hỏi người dùng.
        rejectedFingerprint.withLock { $0 = fingerprint }
        return (.cancelAuthenticationChallenge, nil)
    }

    /// SHA-256 của chứng chỉ lá (leaf), dạng "AB:CD:…" như trình duyệt hiển thị.
    static func fingerprint(of trust: SecTrust) -> String? {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let leaf = chain.first
        else { return nil }
        let der = SecCertificateCopyData(leaf) as Data
        return formatFingerprint(SHA256.hash(data: der))
    }

    // `formatFingerprint` nằm ở TrustDelegate+Fingerprint.swift (không cần Security/CryptoKit,
    // test được trên Windows/Linux).
}

#else

/// Bản rút gọn cho Windows/Linux: giữ đúng những gì HTTPCIClient cần (init, `takeRejectedFingerprint`).
/// Không kiểm tra chứng chỉ, nên phần tin cậy chứng chỉ (TOFU) không chạy khi `swift test`.
/// `formatFingerprint` (TrustDelegate+Fingerprint.swift) là code thật, dùng chung cho cả hai bản.
final class TrustDelegate: NSObject, URLSessionDelegate, Sendable {
    let pinnedFingerprint: String?

    init(pinnedFingerprint: String?) {
        self.pinnedFingerprint = pinnedFingerprint
    }

    /// Không kiểm tra chứng chỉ thì không bao giờ có chứng chỉ bị từ chối.
    func takeRejectedFingerprint() -> String? { nil }
}
#endif
