import SwiftUI

/// Tiêu đề hoặc chú thích của một `Section` trong `List` / `Form`, đủ độ tương phản
/// và co giãn hết cỡ theo Dynamic Type.
///
/// Dùng thay cho `Section("Tiêu đề")`:
/// ```swift
/// Section {
///     ...
/// } header: {
///     SectionHeader("Giao diện")
/// } footer: {
///     SectionHeader("Thao tác này không hoàn tác được.", isFooter: true)
/// }
/// ```
struct SectionHeader: View {
    /// `LocalizedStringKey`: truyền chuỗi có \(...) vẫn được dịch, ví dụ "Còn \(n) việc".
    let title: LocalizedStringKey
    /// Chú thích (footer) dùng chữ nhỏ hơn tiêu đề.
    var isFooter = false

    init(_ title: LocalizedStringKey, isFooter: Bool = false) {
        self.title = title
        self.isFooter = isFooter
    }

    var body: some View {
        Text(title)
            // Font kiểu hệ thống của header bị giới hạn cỡ tối đa (audit báo
            // "Dynamic Type partially unsupported"). Đặt text style rõ ràng để co giãn hết cỡ.
            .font(isFooter ? .footnote : .subheadline.weight(.semibold))
            .foregroundStyle(Color.secondaryText)
    }
}

#Preview {
    List {
        Section {
            Text(verbatim: "…")
        } header: {
            SectionHeader("Giao diện")
        } footer: {
            SectionHeader("Thao tác này không hoàn tác được.", isFooter: true)
        }
    }
}
