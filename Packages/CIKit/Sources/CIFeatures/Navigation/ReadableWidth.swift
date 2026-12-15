import Foundation

/// Giới hạn độ rộng của nội dung để đọc dễ trên màn hình rộng (iPad, Bài 18).
///
/// Danh sách và form kéo dài hết màn hình iPad nằm ngang (hơn 1.000 điểm) thì chữ ở mép trái, giá trị
/// ở mép phải, mắt phải đảo qua lại rất xa. UIKit có sẵn "readable content guide" (khoảng 670 điểm)
/// cho việc này nhưng SwiftUI không có, nên tự tính lề hai bên ở đây: nội dung không rộng quá
/// `maxWidth`, phần thừa chia đều làm lề trái và phải.
///
/// Không import SwiftUI: logic thuần, unit test chạy được bằng `swift test` trên Windows.
/// Phần SwiftUI nằm ở DesignSystem/Components/ReadableContentWidth.swift.
public enum ReadableWidth {
    /// Độ rộng tối đa của nội dung (điểm), gần bằng readable content guide của UIKit.
    public static let maxWidth: CGFloat = 700

    /// Lề mỗi bên để nội dung không rộng quá `maxWidth`. Màn hẹp (iPhone) thì lề 0: dùng hết chiều ngang.
    public static func horizontalMargin(containerWidth: CGFloat, maxWidth: CGFloat = maxWidth) -> CGFloat {
        guard containerWidth > maxWidth else { return 0 }
        return ((containerWidth - maxWidth) / 2).rounded(.down)
    }

    /// Lề mỗi bên cho `contentMargins` trên màn hình rộng (iPad, iPhone Duo mở ra); `nil` = lề mặc định của hệ thống.
    ///
    /// `contentMargins` THAY lề mặc định của List chứ không cộng thêm. Cột chi tiết job của split view hẹp hơn
    /// `maxWidth` (khoảng 450–500 điểm): đặt lề 0 thì thẻ bo góc mất lề, dòng trải sát mép cột như kiểu `.grouped`,
    /// và trên iOS 26 trở lên mép trái thẻ còn nằm dưới cột danh sách (cột này nổi đè lên mép cột chi tiết, lề
    /// mặc định đã tính phần đó). Không cần thu nội dung lại thì trả `nil` để giữ nguyên lề của hệ thống.
    public static func contentMargin(containerWidth: CGFloat, maxWidth: CGFloat = maxWidth) -> CGFloat? {
        let margin = horizontalMargin(containerWidth: containerWidth, maxWidth: maxWidth)
        return margin > 0 ? margin : nil
    }
}
