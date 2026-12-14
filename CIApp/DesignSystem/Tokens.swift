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

/// Độ bo góc chuẩn.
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

/// Kiểu chữ. Luôn dựa trên text style (.largeTitle, .headline…) để tự co giãn theo Dynamic Type.
extension Font {
    static let statValue = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let statLabel = Font.subheadline.weight(.medium)
}
