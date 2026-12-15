import CIMacros
import Foundation
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing
@testable import CIMacrosPlugin

// Bài 31: test macro `#URL`. Không cần trình biên dịch thật: `assertMacroExpansion` đọc đoạn code mẫu
// thành cây cú pháp, gọi thẳng `URLMacro.expansion`, rồi so code sinh ra và lỗi biên dịch với mong đợi.
// Chạy được bằng `swift test` trên Windows và Linux như mọi test khác của package.

/// Macro cần mở rộng: tên dùng trong code mẫu (`#URL`) ứng với kiểu cài đặt nào.
private let macros: [String: MacroSpec] = ["URL": MacroSpec(type: URLMacro.self)]

/// `assertMacroExpansion` của swift-syntax không gắn với XCTest hay Swift Testing: nó gọi `failureHandler`
/// khi sai, ở đây ta báo lại cho Swift Testing đúng dòng test bị sai.
private func assertExpansion(
    _ source: String,
    expandedSource: String,
    diagnostics: [DiagnosticSpec] = [],
    fixedSource: String? = nil,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    assertMacroExpansion(
        source,
        expandedSource: expandedSource,
        diagnostics: diagnostics,
        macroSpecs: macros,
        fixedSource: fixedSource,
        failureHandler: { failure in
            Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
        }
    )
}

/// Lỗi mong đợi ở cột 6 dòng 1, tức tham số của `#URL(` trong code mẫu `#URL(...)`.
private func error(_ diagnostic: URLMacroDiagnostic, column: Int = 6, fixIts: [FixItSpec] = []) -> DiagnosticSpec {
    DiagnosticSpec(id: diagnostic.diagnosticID, message: diagnostic.message, line: 1, column: column, fixIts: fixIts)
}

struct URLMacroExpansionTests {
    @Test func expandsToForceUnwrappedURL() {
        assertExpansion(
            #"#URL("https://github.com/dyno-nexsoft/ios-todo-app")"#,
            expandedSource: #"Foundation.URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!"#
        )
    }

    /// Link `ciapp://` của app (scheme riêng, không phải http) cũng hợp lệ.
    @Test func acceptsCustomScheme() {
        assertExpansion(
            #"let link = #URL("ciapp://job/j-demo-107")"#,
            expandedSource: #"let link = Foundation.URL(string: "ciapp://job/j-demo-107")!"#
        )
    }

    /// Chuỗi thô `#"…"#` giữ nguyên cách viết trong code sinh ra.
    @Test func keepsRawStringLiteral() {
        assertExpansion(
            ##"#URL(#"https://ci.local:8443/api/v1?q=a"#)"##,
            expandedSource: ##"Foundation.URL(string: #"https://ci.local:8443/api/v1?q=a"#)!"##
        )
    }

    @Test func rejectsVariable() {
        let source = #"#URL(address)"#
        assertExpansion(source, expandedSource: source, diagnostics: [error(.notStringLiteral)])
    }

    @Test func rejectsInterpolation() {
        let source = #"#URL("https://\(host)/api")"#
        assertExpansion(source, expandedSource: source, diagnostics: [error(.interpolation)])
    }

    @Test func rejectsEmptyString() {
        let source = #"#URL("")"#
        assertExpansion(source, expandedSource: source, diagnostics: [error(.empty)])
    }

    @Test func rejectsSpaces() {
        let source = #"#URL("https://ci local")"#
        assertExpansion(source, expandedSource: source, diagnostics: [error(.invalid("https://ci local"))])
    }

    /// Thiếu `https://`: báo lỗi kèm đề xuất sửa, áp dụng đề xuất thì ra chuỗi đúng.
    @Test func suggestsHTTPSWhenSchemeIsMissing() {
        let source = #"#URL("github.com/dyno-nexsoft")"#
        assertExpansion(
            source,
            expandedSource: source,
            diagnostics: [error(.missingScheme("github.com/dyno-nexsoft"), fixIts: [FixItSpec(message: "Thêm \"https://\" vào đầu")])],
            fixedSource: #"#URL("https://github.com/dyno-nexsoft")"#
        )
    }

    @Test func rejectsHTTPWithoutHost() {
        let source = #"#URL("https:///jobs")"#
        assertExpansion(source, expandedSource: source, diagnostics: [error(.missingHost("https:///jobs"))])
    }
}

/// Hàm kiểm tra chuỗi mà macro dùng, thử với nhiều chuỗi hơn (không cần dựng code mẫu).
struct URLMacroCheckTests {
    @Test(arguments: [
        "https://github.com",
        "http://192.168.1.10:8080/api/v1",
        "HTTPS://CI.local:8443/",
        "ciapp://connect?server=demo.local",
        "mailto:hello@example.com",
        "https://example.com/a%20b",
    ])
    func acceptsValidURLs(text: String) {
        #expect(URLMacro.check(text) == nil)
    }

    @Test(arguments: [
        ("", URLMacroDiagnostic.empty),
        ("https://ci local", .invalid("https://ci local")),
        ("https://ví-dụ.vn", .invalid("https://ví-dụ.vn")),
        ("ci.local/api/v1", .missingScheme("ci.local/api/v1")),
        ("/api/v1", .missingScheme("/api/v1")),
        ("http://", .missingHost("http://")),
    ])
    func rejectsInvalidURLs(text: String, expected: URLMacroDiagnostic) {
        #expect(URLMacro.check(text) == expected)
    }

    /// Giới hạn của macro: nó chỉ kiểm tra cú pháp. "ci.local:8443" là URL hợp lệ với scheme "ci.local"
    /// (scheme được chứa dấu chấm, như "com.example.app:" của app khác), nên quên "https://" mà có cổng
    /// thì macro không bắt được. Bắt thêm trường hợp này sẽ chặn nhầm scheme hợp lệ.
    @Test func hostWithPortParsesAsScheme() {
        #expect(URLMacro.check("ci.local:8443") == nil)
    }

    /// Mọi lỗi có lời nhắn và mã riêng.
    @Test func everyDiagnosticHasMessageAndUniqueID() {
        let all: [URLMacroDiagnostic] = [.notStringLiteral, .interpolation, .empty, .invalid("x"), .missingScheme("x"), .missingHost("x")]
        #expect(all.allSatisfy { !$0.message.isEmpty && $0.severity == .error })
        #expect(Set(all.map(\.diagnosticID)).count == all.count)
    }
}

/// Dùng macro thật qua trình biên dịch (plugin chạy như một tiến trình riêng): kết quả là `URL`, không optional.
struct URLMacroUsageTests {
    @Test func producesSameURLAsFoundation() {
        let url: URL = #URL("https://ci.local:8443/api/v1")
        #expect(url == URL(string: "https://ci.local:8443/api/v1"))
        #expect(url.host() == "ci.local")
        #expect(url.port == 8443)
    }
}
