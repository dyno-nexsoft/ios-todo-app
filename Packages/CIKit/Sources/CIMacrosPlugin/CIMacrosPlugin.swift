import SwiftCompilerPlugin
import SwiftSyntaxMacros

/// Điểm vào của plugin (Bài 31). Trình biên dịch chạy target này thành một tiến trình riêng, hỏi plugin có
/// những macro nào, rồi gửi từng lời gọi macro sang để mở rộng (expand). Tên kiểu trong `providingMacros`
/// phải khớp `#externalMacro(module: "CIMacrosPlugin", type: "…")` trong Sources/CIMacros/URL.swift.
@main
struct CIMacrosPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [
        URLMacro.self,
    ]
}
