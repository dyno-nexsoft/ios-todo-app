import SwiftUI

/// Sheet "Việc mới": ô nhập tiêu đề, nút Huỷ và nút Thêm.
///
/// View này **không biết gì về database**. Nó chỉ gửi tiêu đề ra ngoài qua closure `onAdd`.
/// Nhờ vậy nó dễ tái sử dụng và dễ preview (xem `#Preview` ở cuối file).
struct AddTodoView: View {
    /// Hàm đóng màn hình hiện tại (sheet), do hệ thống cung cấp qua Environment.
    @Environment(\.dismiss) private var dismiss

    /// Nội dung người dùng đang gõ. `TextField` ghi vào đây qua Binding `$title`.
    @State private var title = ""

    /// Theo dõi và điều khiển việc ô nhập có đang được chọn (bàn phím đang mở) hay không.
    /// Gán `true` thì ô nhập được chọn và bàn phím tự bật lên.
    @FocusState private var isFocused: Bool

    /// Closure do View cha truyền vào, được gọi khi người dùng bấm "Thêm".
    /// Kiểu `(String) -> Void` nghĩa là nhận một String và không trả về gì.
    let onAdd: (String) -> Void

    /// Tiêu đề đã bỏ khoảng trắng thừa, hoặc `nil` nếu không hợp lệ (rỗng, quá dài).
    /// Dùng để bật hoặc tắt nút "Thêm".
    private var normalizedTitle: String? { TodoValidator.normalizedTitle(title) }

    var body: some View {
        // Sheet cần NavigationStack riêng thì mới có thanh tiêu đề và toolbar.
        NavigationStack {
            // Form: giao diện dạng biểu mẫu giống app Cài đặt.
            Form {
                // Chuỗi đầu tiên là placeholder (chữ mờ khi ô còn trống).
                TextField("Ví dụ: Đi chợ", text: $title)
                    .focused($isFocused)     // nối ô nhập với biến @FocusState
                    .submitLabel(.done)      // đổi phím Return trên bàn phím thành "Xong"
                    .onSubmit(save)          // bấm phím đó thì lưu luôn
                    .accessibilityIdentifier("titleField")
            }
            .navigationTitle("Việc mới")
            .navigationBarTitleDisplayMode(.inline)   // tiêu đề nhỏ, nằm giữa thanh điều hướng
            .toolbar {
                // ToolbarItem có `placement` theo VAI TRÒ: iOS tự đặt đúng vị trí và kiểu chữ.
                ToolbarItem(placement: .cancellationAction) {   // nút huỷ, bên trái
                    Button("Huỷ") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {   // nút xác nhận, bên phải, chữ đậm
                    Button("Thêm", action: save)
                        // Tiêu đề không hợp lệ thì nút bị mờ và không bấm được.
                        .disabled(normalizedTitle == nil)
                        .accessibilityIdentifier("saveButton")
                }
            }
            // onAppear chạy một lần khi View vừa hiện ra: chọn sẵn ô nhập để bàn phím bật luôn.
            .onAppear { isFocused = true }
        }
    }

    /// Gửi tiêu đề hợp lệ ra ngoài rồi đóng sheet. Tiêu đề không hợp lệ thì không làm gì.
    private func save() {
        // `guard let normalizedTitle`: mở optional. Nếu là nil thì thoát hàm sớm.
        guard let normalizedTitle else { return }
        onAdd(normalizedTitle)
        dismiss()
    }
}

#Preview {
    // Preview không cần database: truyền một closure rỗng là đủ.
    AddTodoView { _ in }
}
