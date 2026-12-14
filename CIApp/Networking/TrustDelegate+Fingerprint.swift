import Foundation

// Tách khỏi TrustDelegate.swift: phần định dạng thuần tuý, không cần Security/CryptoKit.
// Package.swift (chạy `swift test` trên Windows/Linux) biên dịch file này cùng một
// TrustDelegate thay thế trong SwiftPMShims/, nên unit test kiểm tra đúng code thật của app.
extension TrustDelegate {
    /// Dãy byte → "AB:CD:…" (chữ hoa, cách nhau dấu hai chấm) như trình duyệt hiển thị.
    static func formatFingerprint(_ digest: some Sequence<UInt8>) -> String {
        digest.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}
