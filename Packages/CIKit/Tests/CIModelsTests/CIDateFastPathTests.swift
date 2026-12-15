import Foundation
import Testing
@testable import CIModels

/// Bài 29: đường đọc nhanh của `CIDate.parse` phải cho ĐÚNG kết quả của cách cũ (`ISO8601DateFormatter`).
/// Cách kiểm: đọc mỗi chuỗi bằng cả hai cách rồi so. Chạy được trên Windows/Linux và trên Mac,
/// nên mỗi nền tảng tự so với formatter của chính nó. Giải thích: docs/bai-29-toi-uu-theo-so-do.md
struct CIDateFastPathTests {
    /// Chuỗi đúng định dạng máy chủ trả về: phải đi đường nhanh (nếu không, tối ưu đã mất mà không ai biết).
    @Test(arguments: [
        "2026-12-13T19:09:21.668286Z",
        "2026-12-13T19:09:21Z",
        "2026-12-13T19:09:21.5Z",
        "2026-12-13T19:09:21+07:00",
        "2026-12-13T19:09:21.668286+07:00",
        "2026-12-13T19:09:21-05:30",
    ])
    func serverFormatUsesFastPath(text: String) throws {
        let fast = try #require(CIDate.parseFixedFormat(text))
        try expectSameDate(fast, CIDate.parseWithFormatter(text), text)
    }

    /// Những chuỗi lạ mà đường nhanh KHÔNG đọc: kết quả (kể cả `nil`) phải đến từ đường cũ.
    @Test(arguments: [
        // Formatter cũ vẫn đọc được những chuỗi này (có khi theo cách bất ngờ: 30/2 thành 2/3)
        "2026-12-13T19:09:21.Z", // dấu chấm không có chữ số
        "2026-12-13T19:09:21+0700", // múi giờ không có dấu ":"
        "2026-12-13T19:09:21+07", // múi giờ chỉ có giờ
        "2026-02-30T19:09:21Z", // ngày không có trong tháng
        "2026-12-13T24:00:00Z", // 24 giờ
        "2026-12-13T19:09:21+23:59", // múi giờ quá ±14:00
        " 2026-12-13T19:09:21Z", // khoảng trắng đầu chuỗi
        "2026-12-13T19:09:21Z ", // khoảng trắng cuối chuỗi
        "1500-01-01T00:00:00Z", // trước lịch Gregory (1582)
        // Formatter cũ trả nil
        "2026-12-13T23:59:60Z", // giây 60
        "2026-12-13t19:09:21z", // chữ thường
        "2026-12-13 19:09:21Z", // khoảng trắng thay cho T
        "2026-12-13T19:09:21", // thiếu múi giờ
        "20261213T190921Z", // dạng gọn không có dấu
        "2026-13-01T00:00:00Z", // tháng 13
        "2026-12-13T19:09:21.6a8Z", // chữ trong phần lẻ
        "2026-12-13T19:09Z", // thiếu giây
        "2026-12-13", // chỉ có ngày
        "",
        "không phải ngày",
        "２０２６-12-13T19:09:21Z", // chữ số toàn chiều rộng
    ])
    func unusualStringsFallBack(text: String) throws {
        #expect(CIDate.parseFixedFormat(text) == nil)
        let old = CIDate.parseWithFormatter(text)
        let new = CIDate.parse(text)
        #expect((old == nil) == (new == nil), "\(text): cũ \(String(describing: old)), mới \(String(describing: new))")
        if let old, let new {
            try expectSameDate(new, old, text)
        }
    }

    /// Vài nghìn chuỗi đa dạng tạo bằng công thức cố định: năm 1583–2400, đủ kiểu phần lẻ và múi giờ,
    /// có lẫn ngày/giờ sai (ngày 29–31, giờ 24, phút 60, giây 60) để đi cả hai đường.
    @Test func manyGeneratedStringsMatchFormatter() throws {
        let fractions = ["", ".5", ".66", ".668", ".668286", ".000", ".999999", ".1234567890", ".0001"]
        let zones = ["Z", "+07:00", "-05:30", "+14:00", "-14:00", "+00:00", "-00:00", "+05:45", "-09:30", "-12:00"]
        var random = SplitMix64(seed: 29)
        var fastCount = 0
        for _ in 0..<3_000 {
            let year = 1_583 + Int(random.next() % 818)
            let month = 1 + Int(random.next() % 12)
            let day = 1 + Int(random.next() % 31) // có khi không tồn tại: 31/4, 30/2…
            let hour = Int(random.next() % 25) // có khi là 24
            let minute = Int(random.next() % 61) // có khi là 60
            let second = Int(random.next() % 61) // có khi là 60
            let fraction = fractions[Int(random.next() % UInt64(fractions.count))]
            let zone = zones[Int(random.next() % UInt64(zones.count))]
            let text = String(format: "%04ld-%02ld-%02ldT%02ld:%02ld:%02ld", year, month, day, hour, minute, second)
                + fraction + zone

            let old = CIDate.parseWithFormatter(text)
            let new = CIDate.parse(text)
            #expect((old == nil) == (new == nil), "\(text): cũ \(String(describing: old)), mới \(String(describing: new))")
            if let old, let new {
                try expectSameDate(new, old, text)
            }
            if CIDate.parseFixedFormat(text) != nil {
                fastCount += 1
            }
        }
        // Phần lớn chuỗi hợp lệ nên đi đường nhanh; nếu con số này về 0, đường nhanh đã hỏng.
        #expect(fastCount > 2_000)
    }

    /// Hai Date "giống hệt" khi cùng mili giây và lệch nhau dưới 1 micro giây. Không so `==` tuyệt đối:
    /// trên Windows hai cách cho đúng cùng một số Double (đã thử), nhưng formatter của Apple có thể tính
    /// phần lẻ theo cách khác và lệch ở chữ số thập phân cuối cùng của Double (cỡ 10⁻⁷ giây).
    private func expectSameDate(_ new: Date, _ old: Date?, _ text: String) throws {
        let old = try #require(old, "\(text): formatter cũ không đọc được")
        let newMillis = (new.timeIntervalSince1970 * 1_000).rounded()
        let oldMillis = (old.timeIntervalSince1970 * 1_000).rounded()
        #expect(newMillis == oldMillis, "\(text): mới \(new.timeIntervalSince1970), cũ \(old.timeIntervalSince1970)")
        #expect(abs(new.timeIntervalSince1970 - old.timeIntervalSince1970) < 0.000_001, "\(text)")
    }
}

/// Bộ sinh số giả ngẫu nhiên có hạt giống: lần chạy nào cũng ra đúng một dãy chuỗi.
private struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
