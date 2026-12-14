import CINetworking
import CIShared
import Foundation

/// Đọc nội dung một mã QR thành địa chỉ máy chủ, để điền vào ô "Địa chỉ máy chủ" (Bài 12).
///
/// Mã QR chỉ là một chuỗi chữ, ai cũng tạo được: Wi-Fi, danh thiếp, link web… Hàm này chỉ nhận:
/// - địa chỉ máy chủ, ví dụ `https://ten-may.local`, `ten-may.local:8443`, `192.168.1.10:8080`;
/// - deep link `ciapp://connect?server=<địa chỉ>` (xem DeepLink.swift).
///
/// Không import SwiftUI hay Vision: logic thuần, unit test chạy được cả bằng `swift test` trên Windows.
public enum ServerQRCode {
    enum ParseError: LocalizedError, Equatable {
        /// Ảnh không có mã QR nào.
        case noQRCode
        /// Mã QR rỗng (chỉ có khoảng trắng).
        case empty
        /// Link `ciapp://` của app nhưng không phải link kết nối (ví dụ `ciapp://job/…`) hoặc thiếu `server`.
        case linkWithoutServer
        /// Nội dung không phải địa chỉ máy chủ (Wi-Fi, email, chữ thường…).
        case notServerAddress

        var errorDescription: String? {
            switch self {
            case .noQRCode:
                String(localized: "Không tìm thấy mã QR trong ảnh.")
            case .empty:
                String(localized: "Mã QR không có nội dung.")
            case .linkWithoutServer:
                String(localized: "Link ciapp:// trong mã QR không chứa địa chỉ máy chủ.")
            case .notServerAddress:
                String(localized: "Mã QR không chứa địa chỉ máy chủ CI.")
            }
        }
    }

    /// Địa chỉ máy chủ trong mã QR, giữ nguyên như người dùng gõ (bỏ khoảng trắng ở hai đầu).
    /// Việc thêm `https://` và `/api/v1` để `ServerAddress.normalize` làm lúc bấm Kết nối.
    public static func serverAddress(from payload: String) throws -> String {
        let text = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ParseError.empty }

        if scheme(of: text) == DeepLink.scheme {
            guard let url = URL(string: text), case .connect(let server)? = DeepLink(url: url) else {
                throw ParseError.linkWithoutServer
            }
            return try validated(server)
        }
        return try validated(text)
    }

    /// Ảnh có thể chứa nhiều mã QR: lấy mã ĐẦU TIÊN là địa chỉ máy chủ hợp lệ.
    /// Không mã nào hợp lệ thì báo lỗi của mã đầu tiên.
    public static func serverAddress(fromAnyOf payloads: [String]) throws -> String {
        guard let first = payloads.first else { throw ParseError.noQRCode }
        for payload in payloads {
            if let address = try? serverAddress(from: payload) { return address }
        }
        return try serverAddress(from: first)
    }

    /// Ký tự không bao giờ có trong địa chỉ máy chủ. "@" và ";" loại các mã QR hay gặp nhưng
    /// không liên quan: email (`mailto:a@b.c`), Wi-Fi (`WIFI:S:TenMang;P:matkhau;;`).
    private static let forbiddenCharacters = CharacterSet(charactersIn: "@;,\"'<>\\{}|^`")
        .union(.whitespacesAndNewlines)

    /// Ký tự được phép trong tên máy: chữ, số, "-", "." và các ký tự của địa chỉ IPv6.
    private static let hostCharacters = CharacterSet(charactersIn:
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.:[]")

    private static func validated(_ address: String) throws -> String {
        // Có "://" thì chỉ nhận http và https (`otpauth://`, `ftp://`… là mã QR khác).
        if let scheme = scheme(of: address), !["http", "https"].contains(scheme) {
            throw ParseError.notServerAddress
        }
        guard address.rangeOfCharacter(from: forbiddenCharacters) == nil,
              let url = ServerAddress.normalize(address),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host,
              !host.isEmpty,
              host.unicodeScalars.allSatisfy(hostCharacters.contains),
              // Cổng phải nằm trong 1–65535. Loại số điện thoại `tel:0123456789` (giống "tên:cổng").
              (1...65535).contains(components.port ?? 443)
        else { throw ParseError.notServerAddress }
        return address
    }

    /// Phần trước "://", viết thường. `nil` nếu không có "://" (ví dụ "ci.local:8443").
    private static func scheme(of text: String) -> String? {
        guard let range = text.range(of: "://") else { return nil }
        return text[..<range.lowerBound].lowercased()
    }
}
