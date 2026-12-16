import CIFeatures
import SwiftUI

/// Nội dung cuộn (List, Form) không rộng quá `ReadableWidth.maxWidth` trên màn hình rộng (iPad, Bài 18).
///
/// Dùng:
/// ```swift
/// Form { ... }
///     .readableContentWidth()
/// ```
///
/// - `contentMargins(_:_:for: .scrollContent)` (iOS 17): thêm lề cho phần nội dung BÊN TRONG vùng cuộn.
///   Nền xám và thanh cuộn vẫn trải hết màn hình, chỉ các dòng thu vào giữa.
/// - Chỉ khi `horizontalSizeClass == .regular`. iPhone (và iPad chia đôi màn hình hẹp) giữ nguyên
///   View cũ, không thêm GeometryReader hay lề nào, nên giao diện iPhone không đổi chút nào.
struct ReadableContentWidth: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        if horizontalSizeClass == .regular {
            // GeometryReader đo chiều ngang đang có (xoay iPad, đổi cỡ cửa sổ thì đo lại)
            GeometryReader { proxy in
                content
                    .contentMargins(.horizontal,
                                    // `nil` khi không cần thu nội dung lại (cột chi tiết job): giữ lề mặc định
                                    // của List, không đặt 0 (xem ReadableWidth.contentMargin)
                                    ReadableWidth.contentMargin(containerWidth: proxy.size.width),
                                    for: .scrollContent)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Giới hạn độ rộng nội dung để dễ đọc trên iPad (xem `ReadableContentWidth`).
    func readableContentWidth() -> some View {
        modifier(ReadableContentWidth())
    }
}
