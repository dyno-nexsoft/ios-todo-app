import Foundation

/// Chuẩn hoá địa chỉ máy chủ người dùng gõ vào.
///
/// Người dùng hay gõ thiếu: "ci.local", "ci.local/api/v1", "http://192.168.1.5:8080"…
/// Hàm này biến chúng thành URL gốc của API, ví dụ `https://ci.local/api/v1`.
public enum ServerAddress {
    static let defaultPath = "/api/v1"

    public static func normalize(_ input: String) -> URL? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }

        // Không ghi giao thức → mặc định HTTPS (an toàn hơn HTTP).
        if !text.lowercased().hasPrefix("http://"), !text.lowercased().hasPrefix("https://") {
            text = "https://" + text
        }
        // Bỏ dấu "/" thừa ở cuối: "…/api/v1/" → "…/api/v1"
        while text.hasSuffix("/") { text.removeLast() }

        guard var components = URLComponents(string: text),
              let host = components.host, !host.isEmpty
        else { return nil }

        // Người dùng dán nguyên link tài liệu ".../api/v1/docs" → bỏ "/docs".
        if components.path.hasSuffix("/docs") {
            components.path.removeLast("/docs".count)
        }
        // Chỉ có tên máy → thêm đường dẫn API mặc định.
        if components.path.isEmpty {
            components.path = defaultPath
        }
        components.query = nil
        components.fragment = nil
        return components.url
    }
}
