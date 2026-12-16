import SwiftUI
import UIKit

// MARK: - Design tokens

// Mọi khoảng cách, bo góc, màu, cỡ chữ trong app lấy từ đây.
// Đổi một chỗ → cả app đổi theo, và designer với dev dùng chung "ngôn ngữ".

/// Khoảng cách chuẩn, bội số của 4.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

/// Độ bo góc chuẩn. View của app không dùng (`List` kiểu `.insetGrouped` tự bo góc theo hệ thống);
/// còn khung bao component trong snapshot test (ComponentSnapshotTests) dùng `.md`.
enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 20
}

/// Màu theo VAI TRÒ (semantic), không theo tên màu.
/// Viết `.danger` thay vì `.red`, để sau này đổi màu thương hiệu không phải sửa khắp nơi.
/// Các màu hệ thống tự đổi theo Dark Mode.
extension Color {
    /// Màu thương hiệu (AccentColor trong Assets): #255BE3 (sáng) ≈ 5,7:1 trên nền trắng, #5E8BFF (tối).
    static let brand = Color.accentColor
    static let success = Color.green
    static let warning = Color.orange
    static let danger = Color.red
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    // MARK: Màu CHỮ đạt chuẩn tương phản WCAG AA (≥ 4,5:1)

    // `.green` / `.orange` của hệ thống đẹp cho icon nhưng quá nhạt khi làm chữ trên nền trắng
    // (accessibility audit báo "Contrast failed" ở Bài 7). Chữ thì dùng các token dưới đây.

    /// Chữ màu "thành công": #1E7A34 (sáng) ≈ 5,4:1, #30D158 (tối).
    static let successText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.188, green: 0.820, blue: 0.345, alpha: 1)
            : UIColor(red: 0.118, green: 0.478, blue: 0.204, alpha: 1)
    })

    /// Chữ màu "cảnh báo": #B84A00 (sáng) ≈ 5,2:1, #FF9F0A (tối).
    static let warningText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.000, green: 0.624, blue: 0.039, alpha: 1)
            : UIColor(red: 0.722, green: 0.290, blue: 0.000, alpha: 1)
    })

    /// Chữ màu "nguy hiểm" (nút xoá): #D70015 (sáng) ≈ 5,4:1, #FF6961 (tối).
    static let dangerText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.000, green: 0.412, blue: 0.380, alpha: 1)
            : UIColor(red: 0.843, green: 0.000, blue: 0.082, alpha: 1)
    })

    /// Chữ phụ (tiêu đề nhóm, chú thích, giá trị phụ, việc đã xong).
    ///
    /// Màu `.secondary` mặc định của iOS chỉ đạt khoảng 4,2:1 trên nền xám nhạt, dưới chuẩn
    /// WCAG AA (4,5:1). Bài kiểm tra trợ năng trong UI test đã bắt được lỗi này (Bài 7).
    /// Màu này đạt khoảng 5,4:1 ở chế độ sáng và trên 7:1 ở chế độ tối.
    static let secondaryText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.682, green: 0.682, blue: 0.698, alpha: 1)   // #AEAEB2
            : UIColor(red: 0.388, green: 0.388, blue: 0.400, alpha: 1)   // #636366
    })
}

/// Màu nền của ô icon vuông bo góc đầu dòng, kiểu app Cài đặt của iOS (xem `SettingsLabel`).
///
/// Ô icon của app Cài đặt giữ nguyên màu ở cả chế độ sáng và tối, nên đây là màu CỐ ĐỊNH, không đổi theo
/// Dark Mode. Icon bên trong màu trắng: mọi màu dưới đây đạt ít nhất 4,5:1 với chữ trắng (màu hệ thống
/// `.blue`, `.green` chỉ khoảng 2–4:1), để audit trợ năng không báo "Contrast failed".
enum IconTile {
    /// Xanh dương (#255BE3, như màu thương hiệu ở chế độ sáng) ≈ 5,7:1.
    static let blue = Color(red: 0.145, green: 0.357, blue: 0.890)
    /// Đỏ (#D70015) ≈ 5,4:1.
    static let red = Color(red: 0.843, green: 0.000, blue: 0.082)
    /// Xanh lá (#1E7A34) ≈ 5,4:1.
    static let green = Color(red: 0.118, green: 0.478, blue: 0.204)
    /// Cam (#B84A00) ≈ 5,2:1.
    static let orange = Color(red: 0.722, green: 0.290, blue: 0.000)
    /// Tím (#6E3CBC) ≈ 7:1.
    static let purple = Color(red: 0.431, green: 0.235, blue: 0.737)
    /// Xám (#636366) ≈ 6:1.
    static let gray = Color(red: 0.388, green: 0.388, blue: 0.400)
}

/// Tên SF Symbols của các nút trên thanh điều hướng.
///
/// Từ iOS 26 (Liquid Glass), mỗi nút trên thanh điều hướng đã nằm trong một khung kính tròn. Icon có sẵn
/// vòng tròn (`ellipsis.circle`) thành "vòng tròn trong vòng tròn", nên app hệ thống (Mail, Tệp, Ghi chú)
/// chuyển sang icon không viền. iOS 17–18 không có khung kính, vẫn dùng icon có vòng tròn như trước.
enum ToolbarSymbol {
    /// Nút "…" mở menu thao tác.
    static var more: String {
        if #available(iOS 26, *) { "ellipsis" } else { "ellipsis.circle" }
    }

    /// Nút lọc. `isActive`: đang lọc, icon đặc để người dùng biết danh sách đang bị lọc.
    static func filter(isActive: Bool) -> String {
        if #available(iOS 26, *) {
            isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease"
        } else {
            isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle"
        }
    }
}

extension View {
    /// Nút chính trên thanh điều hướng (Build, Gửi…): iOS 26 tô nền màu nhấn trong khung kính, như nút Gửi
    /// của Mail. iOS 17–18 giữ kiểu chữ đậm mặc định của `.confirmationAction`.
    ///
    /// Chữ trắng trên màu nhấn tối (#5E8BFF) chỉ khoảng 3,3:1, nhưng chữ nút là 17 điểm đậm (chữ lớn theo WCAG),
    /// ngưỡng là 3:1.
    @ViewBuilder
    func prominentToolbarButton() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            self
        }
    }
}

// Kiểu chữ: dùng thẳng text style của hệ thống (.headline, .footnote…) để tự co giãn theo Dynamic Type.
// Không còn token chữ riêng: `statValue`/`statLabel` (từ thời tab Máy chủ còn thẻ thống kê) đã xoá khi
// không View nào dùng nữa.
