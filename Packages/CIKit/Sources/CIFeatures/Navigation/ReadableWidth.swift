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
}
