import Foundation

// Tách khỏi JobComponents.swift (target app) để không phụ thuộc SwiftUI: nằm trong module CIFeatures,
// unit test chạy được trên Windows/Linux (xem docs/test-tren-windows.md).

/// Cách đọc một mã kỹ thuật cho VoiceOver: "sam.lee" → "sam lee", "runner-2" → "runner 2".
public func spokenIdentifier(_ text: String) -> String {
    text.map { ".-_".contains($0) ? " " : String($0) }.joined()
}

// MARK: - Định dạng

public enum JobFormat {
    /// Bỏ emoji / ký hiệu trạng thái ở đầu dòng: "✅ Succeeded" → "Succeeded".
    ///
    /// Icon trạng thái bên cạnh đã nói lên điều đó. Emoji màu còn cao hơn dòng chữ, nên
    /// accessibility audit báo "Text clipped" và đo tương phản sai trên hình emoji.
    /// Log thì vẫn giữ nguyên văn (đó là dữ liệu thô).
    public static func withoutLeadingSymbol(_ text: String) -> String {
        var result = Substring(text)
        while let first = result.first, isStatusSymbol(first) {
            result = result.dropFirst().drop(while: \.isWhitespace)
        }
        return result.isEmpty ? text : String(result)
    }

    /// Emoji hoặc ký hiệu hình (▶ ✔ ❌ 🔍…). Chữ số và ký tự ASCII không tính,
    /// dù Unicode xếp "0"–"9", "#", "*" vào nhóm emoji (vì có dạng 0️⃣ #️⃣).
    static func isStatusSymbol(_ character: Character) -> Bool {
        guard !character.isASCII, let scalar = character.unicodeScalars.first else { return false }
        return scalar.properties.isEmoji || scalar.properties.generalCategory == .otherSymbol
    }

    /// 334 giây → "5 phút, 34 giây" (tiếng Việt) / "5 min, 34 sec" (tiếng Anh).
    /// View truyền `@Environment(\.locale)`; xem `LocaleFormat` (Bài 28).
    public static func duration(_ seconds: TimeInterval, locale: Locale = .autoupdatingCurrent) -> String {
        LocaleFormat.duration(seconds, locale: locale)
    }
}
