# Bài 2: SwiftUI cơ bản

[← Bài 1](bai-01-swift-co-ban.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 3 →](bai-03-luu-du-lieu.md)

SwiftUI mô tả giao diện bằng code: View là **hàm của trạng thái**. Trạng thái đổi thì SwiftUI tự vẽ lại phần liên quan,
không cần tự cập nhật từng nhãn như UIKit. Bài này học View, modifier, `@State`, `@Binding`, `List`, `NavigationStack`,
`sheet`, `toolbar` và `#Preview`.

Ví dụ trong bài lấy từ ba màn hình của app: Kết nối (màn đầu tiên), Build (form chạy job) và danh sách Job.

## Khái niệm

| Khái niệm | Ý chính | Ví dụ trong app |
| --- | --- | --- |
| `struct … : View` + `body` | View là struct nhẹ, tạo lại liên tục; đừng làm việc nặng trong `body` | `JobRow` trong [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift) |
| Modifier | `.padding()`, `.font()`… mỗi modifier bọc View thành View mới; **thứ tự có ý nghĩa** | `.padding(.vertical, Spacing.xxs)` cuối `JobRow` |
| `@State` | trạng thái riêng của View, SwiftUI giữ hộ giữa các lần vẽ | `address`, `isConnecting`, `isScanning` trong [ConnectView.swift](../CIApp/Features/Onboarding/ConnectView.swift) |
| `$` và `@Binding` | `$address` là một *binding*: cho View con đọc **và sửa** trạng thái mà View cha sở hữu | `TextField("Địa chỉ máy chủ", text: $address)`; `@Binding var values` trong `FormFieldRow` ([BuildView.swift](../CIApp/Features/Build/BuildView.swift)) |
| `List`, `ForEach` | danh sách cuộn, phần tử cần `Identifiable` (`Job` có `id`) | `jobList(inSplitView:)` trong [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift) |
| `NavigationStack`, `.navigationDestination` | điều hướng đẩy màn hình; đích được khai báo theo *kiểu dữ liệu* | `NavigationStack(path: $router.jobsPath)` trong JobsView |
| `.sheet`, `.confirmationDialog`, `.alert` | trang trình bày, hộp hỏi lại, thông báo lỗi; hiện khi một `Bool` thành `true` | `.sheet(isPresented: $isScanning)` (quét QR) trong ConnectView |
| `.toolbar` | nút trên thanh tiêu đề | `.toolbar { actionsMenu }` trong [JobDetailView.swift](../CIApp/Features/JobDetail/JobDetailView.swift) |
| `ContentUnavailableView` | màn "trống" chuẩn của iOS | danh sách rỗng, tìm không thấy (`ContentUnavailableView.search`) trong JobsView |
| `#Preview` | xem trước trong Xcode (cần Mac); trên Windows thì xem ảnh CI | cuối mỗi file View |

### Luồng dữ liệu trong màn Kết nối

Đọc [ConnectView.swift](../CIApp/Features/Onboarding/ConnectView.swift) theo đường đi của một lần bấm "Kết nối":

1. `@State private var address = ""`: View **sở hữu** chuỗi địa chỉ.
2. `TextField(…, text: $address)`: ô nhập nhận binding, mỗi phím gõ sửa thẳng `address`.
3. Bấm nút gọi `startConnecting()` → `connect(trusting:)`: đặt `isConnecting = true` (nút hiện vòng quay), mở một
   `Task` gọi `store.connect(to: address, …)`.
4. Lỗi thì gán `errorMessage`: trong `body` có `if let errorMessage { Text(…) }` nên dòng báo lỗi đỏ tự hiện dưới ô
   nhập. Máy chủ dùng chứng chỉ tự ký thì gán `untrustedFingerprint`, và `.alert("Tin cậy chứng chỉ này?", …)` hiện vì
   điều kiện của nó là `untrustedFingerprint != nil`. Thành công thì `ServerStore` đổi kết nối và `RootView` tự chuyển
   sang các tab: ConnectView không tự "mở" màn khác, nó chỉ đổi dữ liệu.

Đó là ý chính của SwiftUI: View không ra lệnh "hiện cái này", mà đổi trạng thái, rồi giao diện đi theo trạng thái.

### Không có Mac thì "nhìn" giao diện ở đâu?

CI chạy UI test trên iPhone Simulator, chụp từng màn hình (`snapshot("02-danh-sach-job")` trong
[ScreenshotTests.swift](../CIAppUITests/ScreenshotTests.swift)) và đăng ảnh vào PR. Ảnh mới nhất của nhánh `main` nằm ở
[docs/screenshots](screenshots/). Đó là cách thay cho `#Preview`.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [ConnectView.swift](../CIApp/Features/Onboarding/ConnectView.swift): `@State`, `TextField` với binding, `if let` trong `body`, `.sheet`, `.alert`, `Task` khi bấm nút.
2. [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift): View nhỏ tái sử dụng (`JobRow`, `JobStateIcon`), bố cục đổi theo cỡ chữ.
3. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): View lớn ghép từ View nhỏ, `List`, `NavigationStack(path:)`, `.refreshable`, `.searchable`.
4. [BuildView.swift](../CIApp/Features/Build/BuildView.swift): form, `@Binding` truyền xuống từng ô (`FormFieldRow`), `.confirmationDialog`.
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
4. Không nhìn code, vẽ ra giấy luồng dữ liệu của màn Kết nối: những `@State` nào, cái nào được truyền đi bằng `$`, hộp
   thoại nào hiện khi nào. Rồi mở `ConnectView.swift` so lại.
   Gợi ý: tập trung vào ai giữ trạng thái, ai chỉ đọc, ai được sửa.

**Tự kiểm tra:**

1. Vì sao không nên gọi mạng trong `body`?
2. `@State` và `@Binding` khác nhau thế nào? Ai "sở hữu" dữ liệu?
3. Vì sao `ForEach` cần phần tử `Identifiable`?
4. Thứ tự modifier ảnh hưởng gì? Cho một ví dụ.
