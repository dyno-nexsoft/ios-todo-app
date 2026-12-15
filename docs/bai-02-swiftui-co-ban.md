# Bài 2: SwiftUI cơ bản

[← Bài 1](bai-01-swift-co-ban.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 3 →](bai-03-luu-du-lieu.md)

SwiftUI mô tả giao diện bằng code: View là **hàm của trạng thái**. Trạng thái đổi thì SwiftUI tự vẽ lại phần liên quan,
không cần tự cập nhật từng nhãn như UIKit. Bài này học View, modifier, `@State`, `@Binding`, `List`, `NavigationStack`,
`sheet`, `toolbar` và `#Preview`.

Code của bài nằm trong app Todo ban đầu. Đọc bằng git:

```powershell
git show e56035d:TodoApp/Features/TodoList/TodoListView.swift
git show e56035d:TodoApp/Features/TodoList/AddTodoView.swift
git show e56035d:TodoApp/Features/TodoList/TodoRow.swift
```

## Khái niệm

| Khái niệm | Ý chính | Ví dụ trong app hiện tại |
| --- | --- | --- |
| `struct … : View` + `body` | View là struct nhẹ, tạo lại liên tục; đừng làm việc nặng trong `body` | [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift) (`JobRow`) |
| Modifier | `.padding()`, `.font()`… mỗi modifier bọc View thành View mới; **thứ tự có ý nghĩa** | mọi View |
| `@State` | trạng thái riêng của View, SwiftUI giữ hộ giữa các lần vẽ | `showingAdd` trong TodoListView |
| `@Binding` | cho View con đọc **và sửa** trạng thái của View cha | `$filter` truyền vào `Picker` |
| `List`, `ForEach`, `Section` | danh sách cuộn, phần tử cần `Identifiable` | [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift) |
| `NavigationStack`, `NavigationLink` | điều hướng đẩy màn hình | JobsView → JobDetailView |
| `.sheet`, `.toolbar`, `.overlay` | trang trình bày, nút trên thanh tiêu đề, lớp phủ (vd `ContentUnavailableView` khi rỗng) | TodoListView |
| `#Preview` | xem trước trong Xcode (cần Mac); trên Windows thì xem ảnh CI | cuối mỗi file View |

### Không có Mac thì "nhìn" giao diện ở đâu?

CI chạy UI test trên iPhone Simulator, chụp từng màn hình (`snapshot("02-danh-sach-job")` trong
[ScreenshotTests.swift](../CIAppUITests/ScreenshotTests.swift)) và đăng ảnh vào PR. Ảnh mới nhất của nhánh `main` nằm ở
[docs/screenshots](screenshots/). Đó là cách thay cho `#Preview`.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. `TodoListView.swift` ở commit `e56035d`: `@Query`, `@State`, `List`, `Picker`, `.sheet`, `.toolbar`.
2. `AddTodoView.swift` ở commit `e56035d`: form nhập, `@Environment(\.dismiss)`, closure `onAdd` truyền dữ liệu ngược lên.
3. [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift): View nhỏ tái sử dụng (`JobRow`, nhãn trạng thái).
4. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): View lớn ghép từ View nhỏ, `.refreshable`, `.searchable`.
5. [ScreenshotTests.swift](../CIAppUITests/ScreenshotTests.swift): màn nào được chụp thành ảnh số mấy.

**Bài tập:**

1. Trong `JobRow` (`CIApp/Features/Jobs/JobComponents.swift`, hiện chỉ có `.padding(.vertical, Spacing.xxs)`), thêm một cặp
   `.padding()` và `.background(Color.yellow)`, rồi đổi thứ tự hai dòng đó. Push nhánh, so ảnh
   `02-danh-sach-job` trong PR với ảnh trong `docs/screenshots/`.
   Gợi ý: modifier bọc từ trong ra ngoài; nền vẽ trước hay sau padding cho kết quả khác nhau.
2. Thêm một dòng chữ nhỏ (ví dụ thời gian tạo job) vào `JobRow`. Xem ảnh 02 và 13 (chữ cỡ lớn) có vỡ bố cục không.
   Gợi ý: dùng `.font(.caption)`, đừng đặt cỡ chữ cố định.
3. Bỏ `.accessibilityIdentifier(...)` của một nút trong JobsView rồi push: UI test nào đỏ? Vì sao UI test tìm nút bằng
   identifier chứ không bằng chữ hiển thị?
   Gợi ý: chữ đổi theo ngôn ngữ (Bài 7); identifier thì không.
4. Viết lại `TodoListView` của commit cũ ra giấy theo trí nhớ, rồi so với bản gốc.
   Gợi ý: tập trung vào luồng dữ liệu: ai giữ trạng thái, ai chỉ đọc.

**Tự kiểm tra:**

1. Vì sao không nên gọi mạng trong `body`?
2. `@State` và `@Binding` khác nhau thế nào? Ai "sở hữu" dữ liệu?
3. Vì sao `ForEach` cần phần tử `Identifiable`?
4. Thứ tự modifier ảnh hưởng gì? Cho một ví dụ.
