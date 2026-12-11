import SwiftUI

/// Kiểu "thẻ" dùng chung: nền, khoảng đệm, bo góc giống nhau ở mọi màn hình.
struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }
}

extension View {
    /// Bọc view thành một thẻ theo Design System.
    func cardStyle() -> some View {
        modifier(CardStyle())
    }
}
