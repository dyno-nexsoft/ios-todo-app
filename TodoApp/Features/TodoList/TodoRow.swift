import SwiftUI

/// Một dòng trong danh sách: vòng tròn trạng thái và tiêu đề. Bấm vào dòng để đánh dấu xong hoặc bỏ đánh dấu.
struct TodoRow: View {
    /// `TodoItem` là class `@Model` (kiểu tham chiếu), nên chỉ cần `let`.
    /// Sửa `todo.done` là sửa thẳng vào object trong database, không cần `@Binding`.
    /// SwiftData tự lưu thay đổi và báo cho mọi View đang hiển thị object này vẽ lại.
    let todo: TodoItem

    var body: some View {
        // Button có 2 phần: `action` (chạy khi bấm) và `label` (nội dung hiển thị).
        Button {
            todo.done.toggle()   // toggle(): đảo Bool, true thành false và ngược lại
        } label: {
            // HStack: xếp các View theo hàng ngang.
            HStack {
                // Image(systemName:): icon SF Symbols có sẵn của Apple.
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    // Hai nhánh của toán tử ? : phải cùng kiểu, nên ghi rõ Color.
                    .foregroundStyle(todo.done ? Color.green : Color.secondary)
                    .font(.title3)   // icon dùng font, nên cỡ icon co giãn theo Dynamic Type
                Text(todo.title)
                    .strikethrough(todo.done)   // gạch ngang chữ khi đã xong
                    // Việc đã xong: chữ phụ đủ tương phản (token Design System), không dùng .secondary
                    .foregroundStyle(todo.done ? Color.secondaryText : Color.primary)
                // Spacer: "lò xo" chiếm hết khoảng trống, đẩy nội dung sang trái.
                Spacer()
            }
            // Mặc định chỉ phần có nội dung mới bấm được. contentShape làm cả hình chữ nhật
            // (kể cả vùng trống do Spacer tạo) đều nhận thao tác bấm.
            .contentShape(Rectangle())
        }
        // .plain: bỏ kiểu nút mặc định (chữ màu xanh), giữ màu chữ bình thường cho dòng.
        .buttonStyle(.plain)
        // Định danh cho UI test, ví dụ "todo-Học SwiftUI".
        .accessibilityIdentifier("todo-\(todo.title)")
        // VoiceOver đọc thêm trạng thái: "Học SwiftUI, Đã xong". UI test cũng đọc giá trị này.
        .accessibilityValue(todo.done ? "Đã xong" : "Chưa xong")
        // Gợi ý VoiceOver đọc sau một nhịp, cho người dùng biết chạm vào thì điều gì xảy ra.
        .accessibilityHint(todo.done ? "Chạm hai lần để đánh dấu chưa xong" : "Chạm hai lần để đánh dấu đã xong")
    }
}
