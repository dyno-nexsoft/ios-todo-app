import Foundation

/// Đọc thời gian dạng ISO 8601 do máy chủ trả về, ví dụ `2026-12-13T19:09:21.668286Z`.
///
/// Vì sao không dùng `JSONDecoder.dateDecodingStrategy = .iso8601`?
/// Chiến lược đó KHÔNG hiểu phần giây lẻ (`.668286`), nên cả trang job sẽ decode lỗi.
/// `ISO8601DateFormatter` với `.withFractionalSeconds` thì chỉ hiểu tối đa 3 chữ số,
/// nên ta cắt phần lẻ còn 3 chữ số (mili giây) trước khi đọc.
///
/// Hai đường đọc (Bài 29, xem docs/bai-29-toi-uu-theo-so-do.md):
/// 1. Đường nhanh `parseFixedFormat`: tự đọc đúng định dạng máy chủ luôn trả về
///    (`yyyy-MM-ddTHH:mm:ss`, có hoặc không phần lẻ, múi giờ `Z` hoặc `±HH:mm`). Gần như mọi chuỗi đi đường này.
/// 2. Đường cũ `parseWithFormatter` (`ISO8601DateFormatter`): cho mọi chuỗi khác. Đường nhanh không
///    chắc chắn (ngày 30/2, giờ 24:00, giây 60, khoảng trắng, múi giờ không có dấu `:`…) thì trả `nil`
///    và để đường cũ quyết định, nên kết quả luôn giống hệt trước khi tối ưu.
///
/// Vì sao không giữ một `ISO8601DateFormatter` dùng chung? Đo trên Windows: dùng lại một formatter vẫn
/// mất khoảng 0,4 s cho 10 000 chuỗi (tạo mới mỗi lần: 1,1 s; đường nhanh: vài mili giây), lại phải
/// khoá vì formatter không `Sendable`. `Date.ISO8601FormatStyle` thì nhanh và `Sendable`, nhưng đọc
/// khác formatter cũ ở vài chuỗi (giây 60, múi giờ +24:00, khoảng trắng đầu chuỗi, sai số dấu phẩy động).
package enum CIDate {
    static func parse(_ text: String) -> Date? {
        parseFixedFormat(text) ?? parseWithFormatter(text)
    }

    /// Cách đọc trước Bài 29, giữ nguyên: tạo `ISO8601DateFormatter` mới mỗi lần (chậm, nhưng an toàn
    /// với Swift 6 vì formatter không ra khỏi hàm). Chỉ còn dùng cho chuỗi đường nhanh không đọc.
    static func parseWithFormatter(_ text: String) -> Date? {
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

    /// Đường nhanh: đọc `yyyy-MM-ddTHH:mm:ss[.lẻ](Z|±HH:mm)` bằng cách đếm từng byte, không cần formatter.
    ///
    /// Trả `nil` khi chuỗi lệch khỏi khuôn này dù chỉ một ký tự, hoặc giá trị nằm ngoài khoảng chắc chắn
    /// hợp lệ (năm trước 1583, tức trước lịch Gregory; ngày không có trong tháng; giờ 24; giây 60;
    /// múi giờ quá ±14:00). `nil` ở đây nghĩa là "để đường cũ quyết định", không phải "chuỗi sai".
    ///
    /// Phần lẻ của giây được CẮT (không làm tròn) còn mili giây, giống `normalizedFraction`.
    static func parseFixedFormat(_ text: String) -> Date? {
        var text = text
        // withUTF8 cho mảng byte liền mạch của chuỗi (chép một lần nếu chuỗi chưa liền mạch)
        return text.withUTF8 { FixedFormatReader(bytes: $0).read() }
    }

    /// JSONDecoder dùng chung cho mọi câu trả lời của máy chủ.
    package static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = parse(text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "Thời gian không hợp lệ: \(text)"
                )
            }
            return date
        }
        return decoder
    }
}

/// Bộ đọc của đường nhanh. Chỉ sống trong `withUTF8`, không giữ con trỏ ra ngoài.
private struct FixedFormatReader {
    let bytes: UnsafeBufferPointer<UInt8>

    func read() -> Date? {
        // Vị trí:  0123456789012345678
        // Chuỗi:   2026-12-13T19:09:21
        guard let year = number(at: 0, digits: 4), byte(at: 4, is: "-"),
              let month = number(at: 5, digits: 2), byte(at: 7, is: "-"),
              let day = number(at: 8, digits: 2), byte(at: 10, is: "T"),
              let hour = number(at: 11, digits: 2), byte(at: 13, is: ":"),
              let minute = number(at: 14, digits: 2), byte(at: 16, is: ":"),
              let second = number(at: 17, digits: 2)
        else { return nil }

        var index = 19
        var millis = 0
        if byte(at: index, is: ".") {
            index += 1
            let start = index
            while index < bytes.count, let digit = digit(at: index) {
                if index - start < 3 {
                    millis = millis * 10 + digit
                }
                index += 1
            }
            let count = index - start
            // "21.Z" (không có chữ số nào): để đường cũ xử lý
            guard count > 0 else { return nil }
            // ".5" → 500 ms, ".66" → 660 ms
            for _ in 0..<max(0, 3 - count) {
                millis *= 10
            }
        }

        let offset: Int
        if byte(at: index, is: "Z") {
            offset = 0
            index += 1
        } else if byte(at: index, is: "+") || byte(at: index, is: "-") {
            let sign = byte(at: index, is: "-") ? -1 : 1
            guard let offsetHour = number(at: index + 1, digits: 2), byte(at: index + 3, is: ":"),
                  let offsetMinute = number(at: index + 4, digits: 2),
                  offsetHour <= 14, offsetMinute <= 59
            else { return nil }
            offset = sign * (offsetHour * 3_600 + offsetMinute * 60)
            index += 6
        } else {
            return nil
        }

        guard index == bytes.count, year >= 1_583, (1...12).contains(month),
              (1...Self.daysIn(month: month, year: year)).contains(day),
              hour <= 23, minute <= 59, second <= 59
        else { return nil }

        let seconds = Self.daysSince1970(year: year, month: month, day: day) * 86_400
            + hour * 3_600 + minute * 60 + second - offset
        // Tính bằng số nguyên mili giây rồi chia một lần, không cộng dồn số lẻ: không có sai số kiểu
        // .1230001. Trên Windows ra đúng cùng số Double với formatter cũ (CIDateFastPathTests)
        return Date(timeIntervalSince1970: Double(seconds * 1_000 + millis) / 1_000)
    }

    private func digit(at index: Int) -> Int? {
        guard index < bytes.count else { return nil }
        let value = Int(bytes[index]) - Int(UInt8(ascii: "0"))
        return (0...9).contains(value) ? value : nil
    }

    /// Số gồm đúng `digits` chữ số ASCII bắt đầu từ `start`; `nil` nếu thiếu hoặc có ký tự khác.
    private func number(at start: Int, digits: Int) -> Int? {
        var value = 0
        for index in start..<(start + digits) {
            guard let digit = digit(at: index) else { return nil }
            value = value * 10 + digit
        }
        return value
    }

    private func byte(at index: Int, is character: Unicode.Scalar) -> Bool {
        index < bytes.count && bytes[index] == UInt8(ascii: character)
    }

    private static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    /// Số ngày từ 1/1/1970 đến ngày đã cho theo lịch Gregory (thuật toán `days_from_civil` của
    /// Howard Hinnant). Chỉ gọi với năm từ 1583, nên mọi số đều dương, phép chia không cần xử lý số âm.
    private static func daysSince1970(year: Int, month: Int, day: Int) -> Int {
        // Coi năm bắt đầu từ tháng 3: ngày 29/2 rơi vào cuối "năm", công thức theo tháng mới đơn giản
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = shiftedYear / 400
        let yearOfEra = shiftedYear - era * 400 // 0...399
        let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1 // 0...365
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear // 0...146096
        return era * 146_097 + dayOfEra - 719_468 // 719 468: số ngày từ 1/3/0000 đến 1/1/1970
    }
}
