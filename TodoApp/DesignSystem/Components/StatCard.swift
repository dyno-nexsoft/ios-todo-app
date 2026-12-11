import SwiftUI

/// Thẻ hiển thị một con số thống kê.
struct StatCard: View {
    let title: String
    let value: Int
    let systemImage: String
    var tint: Color = .brand

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(title, systemImage: systemImage)
                .font(.statLabel)
                .foregroundStyle(tint)
            Text(value, format: .number)
                .font(.statValue)
                .contentTransition(.numericText())   // số đổi thì chạy hiệu ứng lăn số
        }
        .cardStyle()
        // VoiceOver đọc gộp "Đã xong, 3" thay vì hai phần tử rời
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HStack {
        StatCard(title: "Tổng", value: 12, systemImage: "list.bullet")
        StatCard(title: "Đã xong", value: 5, systemImage: "checkmark.circle", tint: .success)
    }
    .padding()
    .background(Color.screenBackground)
}
