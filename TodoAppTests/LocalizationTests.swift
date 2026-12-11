import Foundation
import Testing
@testable import TodoApp

/// Bài 7: kiểm tra String Catalog đã được build vào app và dịch đúng.
///
/// Khi build, Xcode biên dịch `Localizable.xcstrings` thành `vi.lproj` và `en.lproj` trong app.
/// Test mở thẳng bundle `en.lproj` để tra chuỗi, không phụ thuộc ngôn ngữ của Simulator.
struct LocalizationTests {
    /// Bundle chứa bản dịch tiếng Anh. Test host là app, nên `Bundle.main` chính là TodoApp.app.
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
        ("Việc cần làm", "To-dos"),
        ("Thống kê", "Statistics"),
        ("Cài đặt", "Settings"),
        ("Chưa có việc nào", "No tasks yet"),
    ])
    func translatesToEnglish(key: String, expected: String) throws {
        let bundle = try englishBundle()
        #expect(bundle.localizedString(forKey: key, value: nil, table: nil) == expected)
    }

    /// Tiếng Anh có số ít/số nhiều, tiếng Việt thì không. String Catalog lo phần này.
    @Test(arguments: [(1, "1 task left"), (3, "3 tasks left")])
    func englishPlural(count: Int, expected: String) throws {
        let bundle = try englishBundle()
        let format = bundle.localizedString(forKey: "Còn %lld việc", value: nil, table: nil)
        #expect(String.localizedStringWithFormat(format, count) == expected)
    }

    /// rawValue của TodoFilter là mã nội bộ, không phải chữ hiển thị.
    @Test func filterRawValuesAreCodes() {
        #expect(TodoFilter.allCases.map(\.rawValue) == ["all", "pending", "done"])
    }
}
