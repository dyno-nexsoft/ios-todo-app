import Foundation

// Bài 28: định dạng theo vùng (ngày giờ, thời lượng, phần trăm, dung lượng).
//
// Không bao giờ tự ghép số với đơn vị ("\(m) phút", "\(p)%"): mỗi vùng viết khác nhau.
// - 1234,5 (vi_VN) / 1,234.5 (en_US): dấu thập phân và dấu nhóm ngược nhau;
// - "14:05" (vi_VN) / "2:05 PM" (en_US): đồng hồ 24 giờ hay 12 giờ;
// - "86%" (vi_VN, en_US) / "86 %" (fr_FR, có khoảng trắng hẹp);
// - "5 phút, 34 giây" / "5 min, 34 sec": tên đơn vị và cách nối.
// `FormatStyle` của Foundation lấy những quy tắc này từ CLDR (dữ liệu của Unicode, qua thư viện ICU).
//
// Mọi hàm nhận `locale` (và lịch, múi giờ khi cần) làm tham số thay vì đọc ngầm `Locale.current`:
// - View truyền `@Environment(\.locale)`, nên Preview hay snapshot test đặt `.environment(\.locale, …)`
//   cũng đổi theo;
// - unit test truyền `Locale(identifier: "vi_VN")`, `"en_US"` cố định, chạy được trên Windows/Linux.
// Xem docs/bai-28-ban-dia-hoa.md.

public enum LocaleFormat {
    /// 334 giây → "5 phút, 34 giây" (vi) / "5 min, 34 sec" (en). Tối đa hai đơn vị lớn nhất.
    public static func duration(_ seconds: TimeInterval, locale: Locale) -> String {
        Duration.seconds(max(0, seconds.rounded()))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2)
                .locale(locale))
    }

    /// 0.857 → "86%". Không có giá trị (chưa có job nào xong) thì "–".
    public static func percent(_ ratio: Double?, locale: Locale) -> String {
        guard let ratio else { return "–" }
        return ratio.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// Lúc lưu dữ liệu offline: "14:05" nếu trong cùng ngày với `now`, "12 thg 12, 2026, 14:05" nếu từ hôm trước.
    ///
    /// "Cùng ngày" tính theo lịch và múi giờ được truyền vào: 23:30 ở Việt Nam đã là ngày hôm sau ở
    /// múi giờ UTC+9. Test truyền múi giờ cố định để kết quả không phụ thuộc máy chạy test.
    public static func savedTime(_ date: Date, now: Date, locale: Locale,
                                 calendar: Calendar = .autoupdatingCurrent,
                                 timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = calendar
        calendar.timeZone = timeZone
        let sameDay = calendar.isDate(date, inSameDayAs: now)
        let style = Date.FormatStyle(date: sameDay ? .omitted : .abbreviated, time: .shortened,
                                     locale: locale, calendar: calendar, timeZone: timeZone)
        return date.formatted(style)
    }

    /// "25 phút trước" / "25 minutes ago": khoảng cách từ `date` tới `now`, có tên gọi khi được
    /// ("hôm qua" / "yesterday").
    ///
    /// `Date.RelativeFormatStyle` luôn so với giờ hiện tại của máy (kiểu so với một mốc tuỳ chọn,
    /// `Date.AnchoredRelativeFormatStyle`, cần iOS 18; `RelativeDateTimeFormatter` thì Foundation trên
    /// Windows/Linux không có). Nên dời `date` đi đúng độ lệch so với `now`: kết quả như nhau, và test
    /// truyền `now` cố định vẫn ra chuỗi cố định.
    ///
    /// Thời điểm muộn hơn `now` (đồng hồ máy chủ chạy nhanh hơn máy vài giây) tính như `now`: job vừa tạo
    /// không bao giờ ghi "sau 17 giây nữa".
    public static func relative(_ date: Date, now: Date = .now, locale: Locale,
                                calendar: Calendar = .autoupdatingCurrent) -> String {
        let shifted = Date.now.addingTimeInterval(min(date.timeIntervalSince(now), 0))
        return shifted.formatted(Date.RelativeFormatStyle(presentation: .named, unitsStyle: .wide,
                                                          locale: locale, calendar: calendar))
    }

    /// Dung lượng: 12 345 byte → "12 KB" (cách hệ điều hành hiển thị kích thước file).
    public static func byteCount(_ bytes: Int64, locale: Locale) -> String {
        bytes.formatted(ByteCountFormatStyle(style: .file, locale: locale))
    }
}
