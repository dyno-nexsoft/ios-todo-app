import Foundation

/// Đường dẫn mở thẳng một màn hình của app (deep link), dạng `ciapp://…`:
///
/// | URL                       | Mở                         |
/// | ------------------------- | -------------------------- |
/// | `ciapp://job/j-demo-107`  | chi tiết job `j-demo-107`  |
/// | `ciapp://jobs`            | tab Job                    |
/// | `ciapp://build`           | tab Build                  |
/// | `ciapp://status`          | tab Máy chủ                |
/// | `ciapp://settings`        | tab Cài đặt                |
/// | `ciapp://connect?server=ci.local` | màn Kết nối, điền sẵn địa chỉ `ci.local` |
///
/// Link `connect` chỉ chứa ĐỊA CHỈ máy chủ, không bao giờ chứa API key: link và mã QR dễ bị
/// chụp lại, gửi nhầm, lưu trong lịch sử. API key chỉ nằm trong Keychain (xem docs/bai-12-quet-qr.md).
///
/// Ai mở được: bấm vào thông báo (xem JobNotifier.swift), Safari/Ghi chú (gõ link rồi chạm),
/// phím tắt Shortcuts, hoặc lệnh `xcrun simctl openurl booted ciapp://job/j-demo-107` trên máy Mac.
/// iOS biết app nhận scheme `ciapp` nhờ khoá `CFBundleURLTypes` trong Config/CIApp-Info.plist.
///
/// Nằm trong CIShared để UI test dựng URL bằng chính code này (xem LaunchArgument.swift).
public enum DeepLink: Equatable, Sendable {
    case tab(AppTab)
    case job(id: String)
    /// Điền sẵn địa chỉ máy chủ vào màn Kết nối (Bài 12, mã QR). Người dùng tự bấm Kết nối.
    case connect(server: String)

    package static let scheme = "ciapp"

    /// Phân tích URL. Trả về `nil` nếu URL không phải của app hoặc sai dạng: app bỏ qua
    /// link lạ thay vì mở một màn hình sai.
    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let host = url.host()?.lowercased()
        else { return nil }
        // pathComponents của "/j-demo-107" là ["/", "j-demo-107"]: bỏ phần "/" đầu
        let parts = url.pathComponents.filter { $0 != "/" }

        if host == "job" {
            guard parts.count == 1, let id = parts.first, !id.isEmpty else { return nil }
            self = .job(id: id)
        } else if host == "connect" {
            // `queryItems` tự giải mã "%3A" → ":", "%2F" → "/"…
            let server = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?
                .first { $0.name == "server" }?
                .value?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard parts.isEmpty, let server, !server.isEmpty else { return nil }
            self = .connect(server: server)
        } else {
            guard parts.isEmpty, let tab = AppTab(rawValue: host) else { return nil }
            self = .tab(tab)
        }
    }

    /// URL của link, ví dụ để gắn vào thông báo.
    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .tab(let tab):
            components.host = tab.rawValue
        case .job(let id):
            components.host = "job"
            components.path = "/" + id   // URLComponents tự mã hoá ký tự đặc biệt trong id
        case .connect(let server):
            components.host = "connect"
            // Tự mã hoá thay vì gán `queryItems`: `queryItems` để nguyên "&", "=", "+" trong giá trị,
            // nên địa chỉ chứa các ký tự đó sẽ bị đọc lại sai.
            let value = server.addingPercentEncoding(withAllowedCharacters: Self.queryValueAllowed) ?? ""
            components.percentEncodedQuery = "server=" + value
        }
        // Luôn dựng được: scheme và host là chữ thường cố định, path bắt đầu bằng "/"
        return components.url!
    }

    /// Ký tự được để nguyên trong giá trị của query: bỏ "&", "=", "+", "#" khỏi bộ ký tự của query.
    private static let queryValueAllowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+#"))
}
