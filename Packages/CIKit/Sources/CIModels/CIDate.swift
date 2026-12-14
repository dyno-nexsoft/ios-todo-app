import Foundation

/// Đọc thời gian dạng ISO 8601 do máy chủ trả về, ví dụ `2026-12-13T19:09:21.668286Z`.
///
/// Vì sao không dùng `JSONDecoder.dateDecodingStrategy = .iso8601`?
/// Chiến lược đó KHÔNG hiểu phần giây lẻ (`.668286`), nên cả trang job sẽ decode lỗi.
/// `ISO8601DateFormatter` với `.withFractionalSeconds` thì chỉ hiểu tối đa 3 chữ số,
/// nên ta cắt phần lẻ còn 3 chữ số (mili giây) trước khi đọc.
package enum CIDate {
    static func parse(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: normalizedFraction(text)) {
            return date
        }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }

    /// `...21.668286Z` → `...21.668Z`, `...21.5Z` → `...21.500Z`. Không có phần lẻ thì giữ nguyên.
    static func normalizedFraction(_ text: String) -> String {
        guard let dot = text.firstIndex(of: "."),
              let end = text[dot...].firstIndex(where: { $0 == "Z" || $0 == "+" || $0 == "-" })
        else { return text }
        let digits = text[text.index(after: dot)..<end].prefix(3)
        let millis = digits.padding(toLength: 3, withPad: "0", startingAt: 0)
        return String(text[..<dot]) + "." + millis + String(text[end...])
    }

    /// JSONDecoder dùng chung cho mọi câu trả lời của máy chủ.
    package static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parse(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Thời gian không hợp lệ: \(text)")
            }
            return date
        }
        return decoder
    }
}
