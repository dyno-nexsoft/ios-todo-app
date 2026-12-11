import SwiftUI

/// Tiêu đề (hoặc chú thích) của một `Section` trong `List` / `Form`, đủ độ tương phản.
///
/// Dùng thay cho `Section("Tiêu đề")`:
/// ```swift
/// Section {
///     ...
/// } header: {
///     SectionHeader("Giao diện")
/// }
/// ```
struct SectionHeader: View {
    /// `LocalizedStringKey`: truyền chuỗi có \(...) vẫn được dịch, ví dụ "Còn \(n) việc".
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .foregroundStyle(Color.secondaryText)
    }
}

#Preview {
    List {
        Section {
            Text("Nội dung")
        } header: {
            SectionHeader("Giao diện")
        } footer: {
            SectionHeader("Thao tác này không hoàn tác được.")
        }
    }
}
