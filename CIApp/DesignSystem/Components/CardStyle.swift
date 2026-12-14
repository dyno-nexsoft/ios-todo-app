import SwiftUI

/// Kiểu "thẻ" dùng chung: nền, khoảng đệm, bo góc giống nhau ở mọi màn hình.
///
/// `ViewModifier` là một "gói modifier" có tên. Thay vì lặp lại 3 modifier ở nhiều nơi,
/// ta gói chúng lại một lần và gọi `.cardStyle()`.
struct CardStyle: ViewModifier {
    /// `content` là View được áp modifier (ví dụ nội dung bên trong StatCard).
    func body(content: Content) -> some View {
        content
            .padding(Spacing.md)                                   // khoảng đệm bên trong thẻ
            .frame(maxWidth: .infinity, alignment: .leading)       // giãn hết chiều ngang, nội dung căn trái
            // .continuous: kiểu bo góc "mềm" giống icon app iOS
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

extension View {
    /// Bọc view thành một thẻ theo Design System.
    /// Viết dạng extension để gọi gọn `.cardStyle()` thay vì `.modifier(CardStyle())`.
    func cardStyle() -> some View {
        modifier(CardStyle())
    }
}
