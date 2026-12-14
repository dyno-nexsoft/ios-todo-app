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
///
/// Ai mở được: bấm vào thông báo (xem JobNotifier.swift), Safari/Ghi chú (gõ link rồi chạm),
/// phím tắt Shortcuts, hoặc lệnh `xcrun simctl openurl booted ciapp://job/j-demo-107` trên máy Mac.
/// iOS biết app nhận scheme `ciapp` nhờ khoá `CFBundleURLTypes` trong Config/CIApp-Info.plist.
///
/// Nằm trong Shared/ để UI test dựng URL bằng chính code này (xem LaunchArgument.swift).
enum DeepLink: Equatable {
    case tab(AppTab)
    case job(id: String)

    static let scheme = "ciapp"

    /// Phân tích URL. Trả về `nil` nếu URL không phải của app hoặc sai dạng: app bỏ qua
    /// link lạ thay vì mở một màn hình sai.
    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let host = url.host()?.lowercased()
        else { return nil }
        // pathComponents của "/j-demo-107" là ["/", "j-demo-107"]: bỏ phần "/" đầu
        let parts = url.pathComponents.filter { $0 != "/" }

        if host == "job" {
            guard parts.count == 1, let id = parts.first, !id.isEmpty else { return nil }
            self = .job(id: id)
        } else {
            guard parts.isEmpty, let tab = AppTab(rawValue: host) else { return nil }
            self = .tab(tab)
        }
    }

    /// URL của link, ví dụ để gắn vào thông báo.
    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .tab(let tab):
            components.host = tab.rawValue
        case .job(let id):
            components.host = "job"
            components.path = "/" + id   // URLComponents tự mã hoá ký tự đặc biệt trong id
        }
        // Luôn dựng được: scheme và host là chữ thường cố định, path bắt đầu bằng "/"
        return components.url!
    }
}
