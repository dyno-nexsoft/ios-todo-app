# Bài 6: Khung app: Design System, TabView, Dark Mode

[← Bài 5](bai-05-he-sinh-thai-va-ci.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 7 →](bai-07-da-ngon-ngu-va-tro-nang.md)

App "đồ chơi" thành app "sản phẩm" khi mọi màn hình trông thống nhất, có điều hướng rõ ràng, chạy đẹp ở chế độ tối và với
chữ cỡ lớn. Bài này dựng khung đó: **design token**, thanh tab, lựa chọn chế độ màu lưu lại, Dynamic Type.

(Bài 6 làm trên app Todo, PR #2; khung này được giữ lại khi Bài 8 thay nội dung bằng app CI.)

## Design System

Một chỗ định nghĩa khoảng cách, bo góc, màu và kiểu chữ: [Tokens.swift](../CIApp/DesignSystem/Tokens.swift).

| Token | Ví dụ | Quy tắc |
| --- | --- | --- |
| `Spacing` | `.xs` = 8, `.md` = 16 | bội số của 4, không gõ số lẻ trong View |
| `Radius` | `.md` = 12 | |
| Màu theo **vai trò** | `.danger`, `.successText`, `.secondaryText` | viết `.danger` thay vì `.red`; màu chữ phải đạt tương phản WCAG AA (≥ 4,5:1), xem [Bài 7](bai-07-da-ngon-ngu-va-tro-nang.md) |
| `Font` | `.statValue` | luôn dựa trên text style (`.largeTitle`, `.headline`…) để co giãn theo Dynamic Type |

Component dùng lại: [SectionHeader.swift](../CIApp/DesignSystem/Components/SectionHeader.swift),
[ReadableContentWidth.swift](../CIApp/DesignSystem/Components/ReadableContentWidth.swift) (giữ nội dung dễ đọc trên iPad, Bài 18).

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

1. Đổi `Spacing.md` từ 16 thành 24, push, so ảnh `02` và `07` với bản trong `docs/screenshots/`.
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

1. Vì sao đặt màu theo vai trò (`.danger`) thay vì theo tên (`.red`)?
2. Vì sao font phải dựa trên text style?
3. `@AppStorage` lưu enum bằng cách nào?
4. Vì sao màu icon và màu chữ "thành công" lại khác nhau?
