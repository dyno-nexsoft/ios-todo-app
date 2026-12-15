import Foundation
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// Phần cài đặt của macro `#URL("…")` (Bài 31, xem docs/bai-31-swift-macro.md).
///
/// Code này KHÔNG nằm trong app: trình biên dịch chạy nó như một chương trình riêng (plugin) trên máy
/// build (Mac của CI, máy Windows, container Linux) mỗi khi gặp `#URL(...)` trong code. Nó nhận cây cú
/// pháp (AST) của lời gọi macro và trả về cây cú pháp mới thay vào chỗ đó:
///
///     #URL("https://github.com")   →   Foundation.URL(string: "https://github.com")!
///
/// Trước khi trả về, macro kiểm tra chuỗi là URL hợp lệ. Sai thì báo lỗi biên dịch (tiếng Việt) ngay tại
/// dòng code đó, nên dấu `!` trong code sinh ra không bao giờ làm app crash.
public struct URLMacro: ExpressionMacro {
    public static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) throws -> ExprSyntax {
        // Khai báo macro chỉ có một tham số, nên trình biên dịch đã bắt lỗi thiếu hay thừa tham số.
        guard let argument = node.arguments.first?.expression else {
            throw DiagnosticsError(diagnostics: [Diagnostic(node: node, message: URLMacroDiagnostic.notStringLiteral)])
        }
        guard let literal = argument.as(StringLiteralExprSyntax.self) else {
            throw DiagnosticsError(diagnostics: [Diagnostic(node: argument, message: URLMacroDiagnostic.notStringLiteral)])
        }
        // Chuỗi có nội suy `\(…)`: nội dung chỉ biết lúc app chạy, macro không kiểm tra được.
        if literal.segments.contains(where: { $0.is(ExpressionSegmentSyntax.self) }) {
            throw DiagnosticsError(diagnostics: [Diagnostic(node: argument, message: URLMacroDiagnostic.interpolation)])
        }
        // Giá trị thật của chuỗi (đã xử lý ký tự thoát như \u{…}), giống chuỗi app nhận lúc chạy.
        guard let text = literal.representedLiteralValue else {
            throw DiagnosticsError(diagnostics: [Diagnostic(node: argument, message: URLMacroDiagnostic.notStringLiteral)])
        }

        switch URLMacro.check(text) {
        case nil:
            break
        case .missingScheme:
            // Thiếu "https://": đề xuất sửa (fix-it). Trong Xcode, bấm "Fix" là chuỗi được sửa luôn.
            let fixed = StringLiteralExprSyntax(content: "https://" + text)
            let fixIt = FixIt(message: URLMacroFixIt.addHTTPS, changes: [.replace(oldNode: Syntax(literal), newNode: Syntax(fixed))])
            throw DiagnosticsError(diagnostics: [
                Diagnostic(node: argument, message: URLMacroDiagnostic.missingScheme(text), fixIts: [fixIt]),
            ])
        case let problem?:
            throw DiagnosticsError(diagnostics: [Diagnostic(node: argument, message: problem)])
        }

        // Giữ nguyên cách viết chuỗi gốc (kể cả chuỗi thô #"…"#). `Foundation.URL` ghi rõ module để không
        // nhầm với kiểu khác tên `URL` ở nơi dùng macro.
        return "Foundation.URL(string: \(literal.trimmed))!"
    }

    /// Kiểm tra chuỗi URL; trả về lỗi đầu tiên tìm được, hoặc `nil` nếu hợp lệ.
    ///
    /// Dùng `encodingInvalidCharacters: false`: chuỗi có ký tự không được phép trong URL (khoảng trắng,
    /// chữ có dấu…) bị coi là sai, thay vì để Foundation tự mã hoá chúng thành `%20`… như mặc định từ
    /// iOS 17. Chuỗi qua được kiểm tra chặt này thì `URL(string:)` mặc định lúc app chạy cũng chắc chắn
    /// không trả `nil`.
    static func check(_ text: String) -> URLMacroDiagnostic? {
        if text.isEmpty {
            return .empty
        }
        guard let url = strictURL(text) else {
            return .invalid(text)
        }
        guard let scheme = url.scheme, !scheme.isEmpty else {
            return .missingScheme(text)
        }
        // http(s) mà không có tên máy (ví dụ "https:///duong-dan"): URL hợp lệ về cú pháp nhưng không mở được.
        if ["http", "https"].contains(scheme.lowercased()), (url.host ?? "").isEmpty {
            return .missingHost(text)
        }
        return nil
    }

    /// Plugin chạy trên máy build: Mac của CI (macOS mới), Windows, Linux. `encodingInvalidCharacters` có từ
    /// macOS 14; Mac cũ hơn thì `URL(string:)` chưa tự mã hoá ký tự lạ (trả `nil` như mong muốn), vốn đã chặt.
    /// (Vì cùng lý do, ở trên dùng `url.host` có từ lâu thay cho `url.host()` của macOS 13.)
    private static func strictURL(_ text: String) -> URL? {
        if #available(macOS 14, *) {
            return URL(string: text, encodingInvalidCharacters: false)
        }
        return URL(string: text)
    }
}

/// Các lỗi biên dịch của `#URL`, hiện trong Xcode (và trong `swift build`) ngay tại chỗ gọi macro.
enum URLMacroDiagnostic: DiagnosticMessage, Equatable {
    case notStringLiteral
    case interpolation
    case empty
    case invalid(String)
    case missingScheme(String)
    case missingHost(String)

    var message: String {
        switch self {
        case .notStringLiteral:
            "#URL chỉ nhận một chuỗi viết sẵn trong code (string literal), ví dụ #URL(\"https://example.com\"). " +
                "Địa chỉ có lúc app chạy thì dùng URL(string:) và xử lý trường hợp nil."
        case .interpolation:
            "#URL không nhận chuỗi có \\(…): nội dung chỉ biết lúc app chạy nên không kiểm tra được khi biên dịch. " +
                "Dùng URL(string:) và xử lý trường hợp nil."
        case .empty:
            "#URL nhận chuỗi rỗng: hãy ghi địa chỉ, ví dụ #URL(\"https://example.com\")."
        case .invalid(let text):
            "\"\(text)\" không phải URL hợp lệ (có khoảng trắng, chữ có dấu hoặc ký tự không được phép?)."
        case .missingScheme(let text):
            "\"\(text)\" thiếu scheme ở đầu (ví dụ https://): URL không có scheme là đường dẫn tương đối, không mở được."
        case .missingHost(let text):
            "\"\(text)\" thiếu tên máy chủ sau \"//\"."
        }
    }

    /// Mã của lỗi: test (và công cụ) nhận ra lỗi theo mã thay vì theo câu chữ.
    var diagnosticID: MessageID {
        let id = switch self {
        case .notStringLiteral: "notStringLiteral"
        case .interpolation: "interpolation"
        case .empty: "empty"
        case .invalid: "invalid"
        case .missingScheme: "missingScheme"
        case .missingHost: "missingHost"
        }
        return MessageID(domain: "CIMacros.URL", id: id)
    }

    var severity: DiagnosticSeverity { .error }
}

/// Đề xuất sửa đi kèm lỗi thiếu scheme.
enum URLMacroFixIt: FixItMessage {
    case addHTTPS

    var message: String { "Thêm \"https://\" vào đầu" }

    var fixItID: MessageID { MessageID(domain: "CIMacros.URL", id: "addHTTPS") }
}
