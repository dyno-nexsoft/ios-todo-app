import SwiftUI

/// Vòng tròn tiến độ có phần trăm ở giữa.
///
/// Thay cho `Gauge(.accessoryCircularCapacity)`, vì chữ trong Gauge có cỡ cố định,
/// không co giãn theo Dynamic Type (accessibility audit báo lỗi ở Bài 7).
struct ProgressRing: View {
    /// Tiến độ từ 0 đến 1.
    let progress: Double
    var tint: Color = .brand

    /// `@ScaledMetric`: một con số tự phóng to hoặc thu nhỏ theo cỡ chữ người dùng chọn,
    /// tính theo tỉ lệ của text style `relativeTo`. Chữ to thì vòng cũng to theo, chữ không tràn ra ngoài.
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 64
    @ScaledMetric(relativeTo: .subheadline) private var lineWidth: CGFloat = 7

    var body: some View {
        ZStack {
            // Vòng nền mờ
            Circle()
                .stroke(tint.opacity(0.2), lineWidth: lineWidth)
            // Vòng tiến độ: trim cắt đường tròn từ 0 đến `progress`
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))   // bắt đầu từ "12 giờ" thay vì "3 giờ"
            Text(progress, format: .percent.precision(.fractionLength(0)))
                .font(.subheadline.weight(.semibold))   // text style → co giãn theo Dynamic Type
                .monospacedDigit()                      // các chữ số rộng bằng nhau, số đổi không bị nhảy
        }
        .frame(width: size, height: size)
        .animation(.default, value: progress)
        // VoiceOver đọc một phần tử duy nhất: "Tiến độ, 40%"
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tiến độ")
        .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
    }
}

#Preview {
    HStack(spacing: 24) {
        ProgressRing(progress: 0)
        ProgressRing(progress: 0.4)
        ProgressRing(progress: 1, tint: .successText)
    }
    .padding()
}
