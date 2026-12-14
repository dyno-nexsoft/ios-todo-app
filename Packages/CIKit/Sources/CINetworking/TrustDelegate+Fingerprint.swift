import Foundation

// Tách khỏi TrustDelegate.swift: phần định dạng thuần tuý, không cần Security/CryptoKit, nên
// biên dịch và test được cả trên Windows/Linux (cùng với bản TrustDelegate rút gọn trong TrustDelegate.swift).
extension TrustDelegate {
    /// Dãy byte → "AB:CD:…" (chữ hoa, cách nhau dấu hai chấm) như trình duyệt hiển thị.
    static func formatFingerprint(_ digest: some Sequence<UInt8>) -> String {
        digest.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}
