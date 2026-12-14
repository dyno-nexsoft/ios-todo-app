import SwiftUI

/// Thẻ hiển thị một con số thống kê: icon + nhãn ở trên, số to ở dưới.
struct StatCard: View {
    /// `LocalizedStringKey` thay vì `String`: truyền "Tổng" thì SwiftUI tra bản dịch
    /// trong String Catalog. Nếu để kiểu `String`, chữ sẽ không bao giờ được dịch.
    let title: LocalizedStringKey
    let value: Int
    /// Tên icon SF Symbols, ví dụ "checkmark.circle".
    let systemImage: String
    /// Màu nhấn của thẻ. Có giá trị mặc định, nên khi gọi có thể bỏ qua tham số này.
    var tint: Color = .brand

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // Label: icon + chữ đi cùng nhau, tự căn chỉnh theo chuẩn iOS.
            Label(title, systemImage: systemImage)
                .font(.statLabel)
                .foregroundStyle(tint)
            // Text(Int, format: .number): định dạng số theo ngôn ngữ (1.234 hay 1,234).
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
