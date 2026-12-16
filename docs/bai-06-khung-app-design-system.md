# Bài 6: Khung app: Design System, TabView, Dark Mode

[← Bài 5](bai-05-he-sinh-thai-va-ci.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 7 →](bai-07-da-ngon-ngu-va-tro-nang.md)

App "đồ chơi" thành app "sản phẩm" khi mọi màn hình trông thống nhất, có điều hướng rõ ràng, chạy đẹp ở chế độ tối và với
chữ cỡ lớn. Bài này dựng khung đó: **design token**, thanh tab, lựa chọn chế độ màu lưu lại, Dynamic Type.

## Design System

Một chỗ định nghĩa khoảng cách, bo góc, màu và icon: [Tokens.swift](../CIApp/DesignSystem/Tokens.swift).

| Token | Ví dụ | Quy tắc |
| --- | --- | --- |
| `Spacing` | `.xs` = 8, `.md` = 16 | bội số của 4, không gõ số lẻ trong View |
| Màu theo **vai trò** | `.dangerText`, `.successText`, `.secondaryText` | viết `.dangerText` thay vì `.red`; màu chữ phải đạt tương phản WCAG AA (≥ 4,5:1), xem [Bài 7](bai-07-da-ngon-ngu-va-tro-nang.md) |
| `Radius` | `.md` = 12 | View của app không dùng: `List` kiểu `.insetGrouped` tự bo góc theo hệ thống. Chỉ khung bao component trong snapshot test dùng |
| Kiểu chữ | `.headline`, `.footnote` | dùng thẳng text style của hệ thống để co giãn theo Dynamic Type; không có token chữ riêng (`Font.statValue`, `statLabel` từ thời tab Máy chủ còn thẻ thống kê đã xoá khi không còn View nào dùng) |
| `IconTile` | `.blue`, `.red` | màu ô icon kiểu app Cài đặt; cố định ở cả sáng và tối, đạt ≥ 4,5:1 với icon trắng |
| `ToolbarSymbol` | `.more`, `.filter(isActive:)` | icon nút trên thanh điều hướng; iOS 26 trở lên dùng icon không viền (xem dưới) |

Component dùng lại: [SectionHeader.swift](../CIApp/DesignSystem/Components/SectionHeader.swift) (tiêu đề mục, và
`SettingsLabel` / `SettingsIcon`: dòng có ô icon màu như app Cài đặt),
[ReadableContentWidth.swift](../CIApp/DesignSystem/Components/ReadableContentWidth.swift) (giữ nội dung dễ đọc trên iPad, Bài 18).

### Trông như app của Apple (iOS 26 trở lên, Liquid Glass)

Giao diện bám theo Human Interface Guidelines và cách các app hệ thống (Cài đặt, Mail, Danh bạ, Sức khoẻ) tự làm:

| Chỗ | Làm thế nào | Học theo |
| --- | --- | --- |
| Danh sách job | `.listStyle(.plain)`: dòng trải hết bề ngang, đường kẻ thụt vào thẳng mép chữ; nhấn giữ dòng có menu chia sẻ, sao chép link (`JobContextMenu`) | hộp thư của Mail |
| Cột danh sách job trên màn hình rộng | tiêu đề lớn (`.navigationBarTitleDisplayMode(.large)`) | danh sách thư của Mail trên iPad |
| Đầu trang chi tiết job, màn Kết nối | canh giữa, nằm thẳng trên nền (`.listRowBackground(Color.clear)`), không khung thẻ | Danh bạ, Sức khoẻ, trang giới thiệu chức năng trong Cài đặt |
| Dòng trong Cài đặt | `SettingsLabel`: ô vuông bo góc có màu, icon trắng; dòng mở trang web có mũi tên ↗ thay cho chữ xanh | app Cài đặt |
| Chế độ màu | một dòng ghi lựa chọn hiện tại, chạm vào mở trang chọn riêng | Cài đặt → Màn hình & Độ sáng |
| Nút trên thanh điều hướng | iOS 26: mỗi nút đã nằm trong khung kính tròn, nên dùng `ellipsis` thay `ellipsis.circle` (tránh "vòng tròn trong vòng tròn"); nút chính (Build) tô màu nhấn bằng `.glassProminent` | Mail, Tệp, Ghi chú |
| Trạng thái trống, không có kết quả | `ContentUnavailableView`, `ContentUnavailableView.search` | mọi app hệ thống |

Ô icon và đầu trang co giãn theo Dynamic Type (`@ScaledMetric`) nhưng có giới hạn trên, để ở cỡ chữ trợ năng lớn nhất chữ
vẫn còn chỗ. Icon trong ô chỉ để trang trí (`accessibilityHidden`), VoiceOver chỉ đọc chữ.

## Khung điều hướng và lựa chọn của người dùng

| Việc | Code |
| --- | --- |
| Thanh tab ở đáy | `TabView(selection:)` trong [RootView.swift](../CIApp/App/RootView.swift), tab là enum [AppTab](../Packages/CIKit/Sources/CIShared/AppTab.swift) |
| Chế độ màu Hệ thống / Sáng / Tối, nhớ sau khi tắt app | `@AppStorage` + enum [AppAppearance](../CIApp/App/AppAppearance.swift), áp bằng `.preferredColorScheme` |
| Phiên bản app trong Cài đặt | đọc `CFBundleShortVersionString` từ Info.plist: [AppInfo.swift](../Packages/CIKit/Sources/CIShared/AppInfo.swift) |
| Các control hệ thống | `LabeledContent`, `confirmationDialog`, `Link` trong [SettingsView.swift](../CIApp/Features/Settings/SettingsView.swift) |

Màu hệ thống (`systemGroupedBackground`…) tự đổi theo Dark Mode, nên chỉ màu tự định nghĩa mới phải khai báo hai giá trị sáng/tối.

## CI kiểm chứng thế nào

- Unit test: `AppAppearanceTests`, `AppInfoTests` trong [AppShellTests.swift](../CIAppTests/AppShellTests.swift).
- Ảnh: `06-may-chu`, `07-cai-dat`, chế độ tối `08`, `09`, chữ cỡ lớn `13`–`15` trong [docs/screenshots](screenshots/).
- Kiểm tra trợ năng tự động bắt màu chữ quá nhạt ([AccessibilityAuditTests.swift](../CIAppUITests/AccessibilityAuditTests.swift)).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Tokens.swift](../CIApp/DesignSystem/Tokens.swift): token và màu chữ có hai giá trị sáng/tối.
2. [RootView.swift](../CIApp/App/RootView.swift): `TabView`, `@AppStorage`, `.preferredColorScheme`.
3. [AppAppearance.swift](../CIApp/App/AppAppearance.swift): enum lưu được vào UserDefaults.
4. [SettingsView.swift](../CIApp/Features/Settings/SettingsView.swift): `Form`, `Picker`, `LabeledContent`, `confirmationDialog`.
5. [ScreenshotTests.swift](../CIAppUITests/ScreenshotTests.swift): `testCaptureDarkMode`, `testCaptureLargeText`.

**Bài tập:**

1. Đổi `Spacing.md` từ 16 thành 24, push, so ảnh `03` (chi tiết job), `04` (log), `06` (máy chủ, mục Thống kê) và `18`
   (khoá app) với bản trong `docs/screenshots/`. Ảnh `02` (danh sách) không đổi: tìm `Spacing.md` trong repo để biết vì sao.
   Gợi ý: một token đổi, cả app đổi theo: đó là lợi ích của design system.
2. Đổi `Color.secondaryText` ở chế độ sáng thành xám nhạt hơn (ví dụ `#9A9AA0`), push: `AccessibilityAuditTests` báo
   "Contrast failed" ở đâu?
   Gợi ý: tính tỉ lệ tương phản bằng một trang "contrast checker" bất kỳ trước khi chọn màu.
3. Thêm vào Cài đặt một `Picker` cỡ chữ log (nhỏ, vừa, lớn) lưu bằng
   `@AppStorage`, áp vào màn Log. Xem ảnh `04-log`.
   Gợi ý: lưu enum `String` giống `AppAppearance`.
4. Tìm một chỗ trong View đang gõ số khoảng cách trực tiếp (`git grep -n "padding([0-9]"`), thay bằng token.
   Gợi ý: SwiftLint không bắt lỗi này; review code thì bắt.

**Tự kiểm tra:**

1. Vì sao đặt màu theo vai trò (`.dangerText`) thay vì theo tên (`.red`)?
2. Vì sao font phải dựa trên text style?
3. `@AppStorage` lưu enum bằng cách nào?
4. Vì sao màu icon và màu chữ "thành công" lại khác nhau?
