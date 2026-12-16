import Foundation
import Testing
@testable import CIFeatures

/// Bài 28: định dạng theo vùng với `Locale` cố định (docs/bai-28-ban-dia-hoa.md).
///
/// Chuỗi kết quả lấy từ dữ liệu CLDR của thư viện ICU, nên có thể khác nhau chút ít giữa các bản
/// Foundation: Windows/Linux (swift-foundation + ICU đi kèm toolchain) và iOS (ICU của Apple, đổi theo
/// từng bản iOS). Ví dụ đã gặp: tiếng Anh dùng khoảng trắng hẹp U+202F trước "PM"; ICU ghi "kB" còn
/// app Tệp của Apple quen ghi "KB"; tiếng Việt đặt giờ trước ngày ("14:05 11 thg 12, 2026").
/// Vì vậy test:
/// - đổi mọi loại khoảng trắng về dấu cách thường trước khi so (`normalized`);
/// - chỉ so nguyên chuỗi khi quy tắc chắc chắn giống nhau ở mọi nơi ("86%", "14:04");
/// - còn lại kiểm tra phần cốt lõi (số, tên đơn vị, dấu thập phân), không so cả câu.
/// Các test này chạy bằng `swift test` (Windows, Linux trên CI); trên Apple chỉ kiểm chứng bằng ảnh chụp.
struct LocaleFormatTests {
    private let vietnamese = Locale(identifier: "vi_VN")
    private let english = Locale(identifier: "en_US")

    /// Lịch và múi giờ cố định: kết quả không phụ thuộc máy chạy test.
    private let utc = TimeZone(identifier: "UTC")!
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar
    }

    /// 14/12/2026 14:05:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_797_257_100)

    /// U+202F (khoảng trắng hẹp không ngắt), U+00A0 (không ngắt) → dấu cách thường.
    private func normalized(_ text: String) -> String {
        String(text.map { $0.isWhitespace ? " " : $0 })
    }

    // MARK: - Thời lượng

    @Test func durationUsesUnitNamesOfLanguage() {
        #expect(normalized(LocaleFormat.duration(334, locale: vietnamese)) == "5 phút, 34 giây")
        #expect(normalized(LocaleFormat.duration(334, locale: english)) == "5 min, 34 sec")
    }

    @Test func durationKeepsTwoLargestUnits() {
        // 1 giờ 2 phút 5 giây: bỏ giây
        let viText = normalized(LocaleFormat.duration(3_725, locale: vietnamese))
        #expect(viText.contains("1 giờ") && viText.contains("2 phút") && !viText.contains("giây"))
        let enText = normalized(LocaleFormat.duration(3_725, locale: english))
        #expect(enText.contains("1 hr") && enText.contains("2 min") && !enText.contains("sec"))
    }

    @Test func negativeDurationBecomesZero() {
        // Đồng hồ máy chủ lệch: job "xong trước khi bắt đầu" thì hiện 0 giây chứ không phải số âm
        #expect(normalized(LocaleFormat.duration(-5, locale: english)) == "0 sec")
    }

    /// Hàm cũ vẫn dùng được; truyền locale thì ra đúng ngôn ngữ đó.
    @Test func jobFormatDurationForwardsLocale() {
        #expect(JobFormat.duration(334, locale: vietnamese) == LocaleFormat.duration(334, locale: vietnamese))
    }

    // MARK: - Phần trăm

    @Test func percentRoundsToWholeNumber() {
        #expect(LocaleFormat.percent(0.857, locale: vietnamese) == "86%")
        #expect(LocaleFormat.percent(0.857, locale: english) == "86%")
        #expect(LocaleFormat.percent(1, locale: english) == "100%")
    }

    @Test func percentFollowsRegionRules() {
        // Tiếng Pháp có khoảng trắng trước dấu %: lý do không được tự ghép "\(n)%"
        #expect(normalized(LocaleFormat.percent(0.857, locale: Locale(identifier: "fr_FR"))) == "86 %")
    }

    @Test func missingPercentShowsDash() {
        #expect(LocaleFormat.percent(nil, locale: english) == "–")
    }

    // MARK: - Ngày giờ

    @Test func savedTodayShowsOnlyTime() {
        let minuteAgo = now.addingTimeInterval(-60)
        // Tiếng Việt: đồng hồ 24 giờ
        #expect(LocaleFormat.savedTime(minuteAgo, now: now, locale: vietnamese, calendar: calendar, timeZone: utc)
            == "14:04")
        // Tiếng Anh (Mỹ): đồng hồ 12 giờ
        let enText = normalized(LocaleFormat.savedTime(minuteAgo, now: now, locale: english,
                                                       calendar: calendar, timeZone: utc))
        #expect(enText == "2:04 PM")
    }

    @Test func savedEarlierShowsDateToo() {
        let threeDaysAgo = now.addingTimeInterval(-3 * 86_400)
        let viText = normalized(LocaleFormat.savedTime(threeDaysAgo, now: now, locale: vietnamese,
                                                       calendar: calendar, timeZone: utc))
        #expect(viText.contains("11") && viText.contains("thg 12") && viText.contains("14:05"))
        let enText = normalized(LocaleFormat.savedTime(threeDaysAgo, now: now, locale: english,
                                                       calendar: calendar, timeZone: utc))
        #expect(enText.contains("Dec 11") && enText.contains("2:05 PM"))
    }

    /// "Hôm nay" tính theo múi giờ: 23:30 ngày 14 ở UTC đã là 06:30 ngày 15 ở Việt Nam (UTC+7).
    @Test func sameDayDependsOnTimeZone() throws {
        let lateEvening = Date(timeIntervalSince1970: 1_797_291_000)   // 14/12/2026 23:30 UTC
        let saigon = try #require(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
        let nextMorning = lateEvening.addingTimeInterval(8 * 3_600)    // 15/12 07:30 UTC = 14:30 ở Việt Nam

        // Ở UTC: hai thời điểm khác ngày → có cả ngày tháng
        let inUTC = LocaleFormat.savedTime(lateEvening, now: nextMorning, locale: vietnamese,
                                           calendar: calendar, timeZone: utc)
        #expect(inUTC.contains("thg 12"))
        // Ở Việt Nam: cùng ngày 15 → chỉ có giờ. ICU trên Windows ghi "6:30"; bản CLDR khác có thể ghi "06:30".
        let inSaigon = LocaleFormat.savedTime(lateEvening, now: nextMorning, locale: vietnamese,
                                              calendar: calendar, timeZone: saigon)
        #expect(inSaigon.hasSuffix("6:30") && !inSaigon.contains("thg"))
    }

    @Test func relativeTimeUsesLanguage() {
        // 25 phút 10 giây: cách làm tròn nào cũng ra 25 phút
        let earlier = now.addingTimeInterval(-(25 * 60 + 10))
        #expect(LocaleFormat.relative(earlier, now: now, locale: vietnamese, calendar: calendar) == "25 phút trước")
        #expect(LocaleFormat.relative(earlier, now: now, locale: english, calendar: calendar) == "25 minutes ago")
    }

    @Test func relativeTimeNeverPointsToTheFuture() {
        // Đồng hồ máy chủ nhanh hơn máy 17 giây: job vừa tạo vẫn là "bây giờ", không phải "sau 17 giây nữa"
        let skewed = now.addingTimeInterval(17)
        for locale in [vietnamese, english] {
            #expect(LocaleFormat.relative(skewed, now: now, locale: locale, calendar: calendar)
                == LocaleFormat.relative(now, now: now, locale: locale, calendar: calendar))
        }
    }

    @Test func relativeTimeUsesNamesWhenPossible() {
        let yesterday = now.addingTimeInterval(-86_400)
        // Viết hoa chữ đầu hay không tuỳ ngữ cảnh (đầu câu, giữa câu) và bản ICU: so chữ thường
        #expect(LocaleFormat.relative(yesterday, now: now, locale: vietnamese, calendar: calendar)
            .lowercased() == "hôm qua")
        #expect(LocaleFormat.relative(yesterday, now: now, locale: english, calendar: calendar)
            .lowercased() == "yesterday")
    }

    // MARK: - Dung lượng

    @Test func byteCountUsesDecimalSeparatorOfRegion() {
        // 5,4 MB (vi) / 5.4 MB (en): dấu thập phân theo vùng
        #expect(LocaleFormat.byteCount(5_400_000, locale: vietnamese).contains("5,4"))
        #expect(LocaleFormat.byteCount(5_400_000, locale: english).contains("5.4"))
        #expect(LocaleFormat.byteCount(5_400_000, locale: english).contains("MB"))
    }

    @Test func byteCountRoundsKilobytes() {
        // "12 kB" (ICU) hay "12 KB" (Apple): chỉ kiểm tra số và đơn vị, không phân biệt hoa thường
        let text = normalized(LocaleFormat.byteCount(12_345, locale: english)).lowercased()
        #expect(text == "12 kb")
    }

    // MARK: - Ngôn ngữ viết từ phải sang trái

    /// Tiếng Ả Rập (Ai Cập) dùng chữ số Ả Rập-Ấn Độ (٠١٢…) và dấu phần trăm riêng (٪):
    /// app không phải làm gì, FormatStyle tự đổi. Chỉ để thấy vì sao không tự ghép số.
    /// Ghi rõ `@numbers=arab`: người dùng (và bản CLDR) có thể chọn chữ số Latinh cho cùng vùng.
    @Test func arabicUsesItsOwnDigits() {
        let text = LocaleFormat.percent(0.857, locale: Locale(identifier: "ar_EG@numbers=arab"))
        #expect(text.contains("٨٦"))
        #expect(!text.contains("86"))
    }
}
