import Foundation

// Chỉ dùng cho Package.swift (`swift test` trên Windows/Linux), KHÔNG nằm trong target Xcode.
//
// `String(localized:)` tra bản dịch trong String Catalog của app, nhưng Foundation trên
// Windows/Linux không có hàm này (cũng không có String Catalog). Bản thay thế trả nguyên câu
// tiếng Việt viết trong code (ngôn ngữ gốc của app), nên test so được đúng câu đó.
#if !canImport(Darwin)
extension String {
    init(localized value: String) {
        self = value
    }
}
#endif
