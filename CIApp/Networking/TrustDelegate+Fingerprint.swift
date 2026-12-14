import Foundation

// Tách khỏi TrustDelegate.swift: phần định dạng thuần tuý, không cần Security/CryptoKit.
// Package.swift (chạy `swift test` trên Windows/Linux) biên dịch file này cùng một
// TrustDelegate thay thế trong SwiftPMShims/, nên unit test kiểm tra đúng code thật của app.
extension TrustDelegate {
    /// Dãy byte → "AB:CD:…" (chữ hoa, cách nhau dấu hai chấm) như trình duyệt hiển thị.
    static func formatFingerprint<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}
