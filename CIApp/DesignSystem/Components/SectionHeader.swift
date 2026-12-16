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

/// Nhãn của một dòng kiểu app Cài đặt: ô vuông bo góc có màu, icon trắng bên trong, chữ bên phải.
///
/// Dùng làm nhãn của `Toggle`, `LabeledContent`, `NavigationLink`, `Link`:
/// ```swift
/// Toggle(isOn: $isOn) {
///     SettingsLabel("Báo khi job xong", systemImage: "bell.badge.fill", tile: IconTile.red)
/// }
/// ```
///
/// - Là một `Label`, nên `List` / `Form` tự thụt đường kẻ giữa các dòng vào thẳng mép chữ, như app Cài đặt.
/// - Ô icon co giãn theo Dynamic Type (`@ScaledMetric`), nhưng không to quá 1,5 lần để chữ còn chỗ ở cỡ chữ trợ năng.
/// - Icon chỉ để trang trí: VoiceOver chỉ đọc chữ.
struct SettingsLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    let tile: Color

    init(_ title: LocalizedStringKey, systemImage: String, tile: Color) {
        self.title = title
        self.systemImage = systemImage
        self.tile = tile
    }

    /// Cạnh ô icon: 29 điểm ở cỡ chữ mặc định, như app Cài đặt.
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 29

    var body: some View {
        Label {
            Text(title)
        } icon: {
            SettingsIcon(systemImage: systemImage, tile: tile, size: min(size, 44))
        }
    }
}

/// Ô icon vuông bo góc kiểu app Cài đặt (xem `SettingsLabel`).
struct SettingsIcon: View {
    let systemImage: String
    let tile: Color
    var size: CGFloat = 29

    var body: some View {
        // Co icon vào khung 62% cạnh ô: icon rộng (server.rack) hay cao (bell.badge) đều nằm gọn trong ô,
        // không lấp kín ô như khi đặt cỡ chữ cố định.
        Image(systemName: systemImage)
            .resizable()
            .scaledToFit()
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .frame(width: size * 0.62, height: size * 0.62)
            .frame(width: size, height: size)
            .background(tile, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    List {
        Section {
            Text(verbatim: "…")
            Toggle(isOn: .constant(true)) {
                SettingsLabel("Báo khi job xong", systemImage: "bell.badge.fill", tile: IconTile.red)
            }
        } header: {
            SectionHeader("Giao diện")
        } footer: {
            SectionHeader("Thao tác này không hoàn tác được.", isFooter: true)
        }
    }
}
