import CIModels
import Foundation
import Testing
@testable import CIApp

/// Kiểm tra String Catalog đã được build vào app và dịch đúng.
///
/// Khi build, Xcode biên dịch `Localizable.xcstrings` thành `vi.lproj` và `en.lproj` trong app.
/// Test mở thẳng bundle `en.lproj` để tra chuỗi, không phụ thuộc ngôn ngữ của Simulator.
struct LocalizationTests {
    /// Bundle chứa bản dịch tiếng Anh. Test host là app, nên `Bundle.main` chính là CIApp.app.
    private func englishBundle() throws -> Bundle {
        let path = try #require(Bundle.main.path(forResource: "en", ofType: "lproj"),
                                "Không thấy en.lproj: String Catalog chưa được build vào app?")
        return try #require(Bundle(path: path))
    }

    @Test func appShipsVietnameseAndEnglish() {
        let localizations = Set(Bundle.main.localizations)
        #expect(localizations.isSuperset(of: ["vi", "en"]))
    }

    @Test(arguments: [
        ("Job", "Jobs"),
        ("Máy chủ", "Server"),
        ("Cài đặt", "Settings"),
        ("Đang chạy", "Running"),
        ("Lỗi", "Failed"),
        ("Kết nối máy chủ CI", "Connect to CI server"),
        ("Báo khi job xong", "Notify when a job finishes"),
        ("Khoá bằng Face ID", "Lock with Face ID"),
        ("Mở khoá", "Unlock"),
        ("Chưa có dữ liệu", "No data yet"),        // widget (Bài 11)
        ("Mở job lỗi gần nhất", "Open Latest Failed Job"),   // App Intent
        ("Quét mã QR", "Scan QR code"),
        ("Ủng hộ tác giả", "Support the author"),
        ("Live Activity khi build", "Live Activity during builds"),   // Bài 14
        ("Xoá dữ liệu đã lưu", "Clear saved data"),   // Bài 15
        ("Thống kê", "Statistics"),   // Bài 16
        ("Tỉ lệ thành công", "Success rate"),
        ("Tên job, số job, nhánh", "Job name, number, branch"),   // Bài 17: gợi ý trong ô tìm kiếm
        ("Chia sẻ link job", "Share job link"),
        ("Đã xem", "Seen"),   // Bài 27: nút trên widget
        ("Mở danh sách job", "Open Job List"),   // Bài 27: intent của nút Trung tâm điều khiển
    ])
    func translatesToEnglish(key: String, expected: String) throws {
        let bundle = try englishBundle()
        #expect(bundle.localizedString(forKey: key, value: nil, table: nil) == expected)
    }

    /// Chuỗi có tham số: `Text("Lần chạy #\(n)")` có khoá "Lần chạy #%lld".
    @Test func formatsInterpolatedKey() throws {
        let bundle = try englishBundle()
        let format = bundle.localizedString(forKey: "Lần chạy #%lld", value: nil, table: nil)
        #expect(String(format: format, 108) == "Run #108")
    }

    /// Dòng lỗi trên widget: `Text("\(label) · Lỗi")` có khoá "%@ · Lỗi".
    @Test func formatsWidgetFailureLine() throws {
        let bundle = try englishBundle()
        let format = bundle.localizedString(forKey: "%@ · Lỗi", value: nil, table: nil)
        #expect(String(format: format, "#107") == "#107 · Failed")
    }

    /// Dòng báo mất mạng (Bài 15): `Text("Đang xem dữ liệu lưu lúc \(time)")` có khoá "… %@".
    @Test func formatsOfflineBanner() throws {
        let bundle = try englishBundle()
        let format = bundle.localizedString(forKey: "Đang xem dữ liệu lưu lúc %@", value: nil, table: nil)
        #expect(String(format: format, "14:05") == "Showing data saved at 14:05")
    }

    // MARK: - Số nhiều (Bài 28)

    /// `String(localized:)` với số trong câu: Foundation chọn dạng "one" hay "other" theo luật số nhiều
    /// của tiếng Anh (CLDR), từ variations "plural" trong String Catalog (Xcode biên dịch thành
    /// `Localizable.stringsdict` trong `en.lproj`).
    private func english(_ value: String.LocalizationValue) throws -> String {
        try String(localized: value, bundle: englishBundle(), locale: Locale(identifier: "en_US"))
    }

    @Test(arguments: [
        (1, "Based on the latest 1 job."),
        (100, "Based on the latest 100 jobs."),
    ])
    func pluralizesStatsFooter(count: Int, expected: String) throws {
        #expect(try english("Tính trên \(count) job gần nhất.") == expected)
    }

    @Test(arguments: [
        (1, "1 job"),
        (0, "0 jobs"),   // tiếng Anh: 0 cũng là "other"
        (3, "3 jobs"),
    ])
    func pluralizesChartValue(count: Int, expected: String) throws {
        #expect(try english("Số job: \(count)") == expected)
    }

    /// Hai số trong một câu: mỗi số một substitution, chọn dạng riêng.
    @Test(arguments: [
        (1, 1, "1 job is running and 1 job is queued."),
        (1, 2, "1 job is running and 2 jobs are queued."),
        (3, 0, "3 jobs are running and 0 jobs are queued."),
    ])
    func pluralizesEachNumberSeparately(running: Int, queued: Int, expected: String) throws {
        #expect(try english("Có \(running) job đang chạy và \(queued) job đang chờ.") == expected)
    }

    /// Mọi trạng thái job đều có bản dịch (thêm trạng thái mới mà quên dịch thì test đỏ).
    @Test(arguments: [JobState.running, .queued, .succeeded, .failed, .cancelled])
    func everyJobStateIsTranslated(state: JobState) throws {
        let bundle = try englishBundle()
        let key = state.title.key   // khoá tiếng Việt, ví dụ "Đang chạy"
        let english = bundle.localizedString(forKey: key, value: "MISSING", table: nil)
        #expect(english != "MISSING")
        #expect(english != key)
    }
}
