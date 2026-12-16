# Bài 7: Đa ngôn ngữ và trợ năng

[← Bài 6](bai-06-khung-app-design-system.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 8 →](bai-08-app-ci-rest-api.md)

Một app tốt dùng được bằng nhiều ngôn ngữ và dùng được bởi người khiếm thị (VoiceOver), người cần chữ to (Dynamic Type),
người nhìn kém màu (tương phản). Bài này làm hai việc: dịch app sang tiếng Anh, và để máy tự kiểm tra trợ năng trên mọi màn hình.
Phần nâng cao (số nhiều phức tạp, định dạng theo `Locale`, bố cục phải sang trái) ở [Bài 28](bai-28-ban-dia-hoa.md).

## Đa ngôn ngữ bằng String Catalog

- Ngôn ngữ gốc là **tiếng Việt** (`developmentLanguage: vi` trong [project.yml](../project.yml)): chuỗi trong code viết tiếng Việt.
- Bản dịch nằm trong một file: [Localizable.xcstrings](../CIApp/Resources/Localizable.xcstrings) (JSON). Xcode tự thêm khoá mới khi build.
- `Text("Cài đặt")` nhận `LocalizedStringKey` nên **được dịch**; `Text(someString)` với biến kiểu `String` thì **không**
  được dịch. Chuỗi ngoài View dùng `String(localized:)` hoặc `LocalizedStringResource`.
- Số ít / số nhiều: tiếng Việt không đổi ("3 job"), tiếng Anh thì đổi ("1 job" / "3 jobs"): khai báo biến thể trong catalog.
- iOS cho mỗi app một ngôn ngữ riêng: nút "Ngôn ngữ" trong Cài đặt mở trang Cài đặt của iOS (`openSettingsURLString`). Bên phải dòng đó ghi ngôn ngữ app đang dùng, viết bằng chính ngôn ngữ ấy ("Tiếng Việt", "English"): `currentLanguageName` (`AppearanceSection` trong [SettingsSections.swift](../CIApp/Features/Settings/SettingsSections.swift)) lấy mã từ `Bundle.main.preferredLocalizations` rồi đọc tên bằng `Locale.localizedString(forLanguageCode:)`.
- Trên Windows (và trên CI Linux), [check-translations.py](../ci/check-translations.py) kiểm tra mọi chuỗi đều có bản tiếng Anh.

## Trợ năng

| Việc | Cách làm | Ví dụ |
| --- | --- | --- |
| Gộp một dòng thành một phần tử cho VoiceOver | `.accessibilityElement(children: .combine)` | `ServiceRow` ([StatusView.swift](../CIApp/Features/Status/StatusView.swift)): "Máy chủ, Hoạt động"; `JobRow` |
| Đọc giá trị, gợi ý | `.accessibilityValue(…)`, `.accessibilityHint(…)` | [BuildStatsSection.swift](../CIApp/Features/Status/BuildStatsSection.swift), [SettingsSections.swift](../CIApp/Features/Settings/SettingsSections.swift) |
| Ẩn biểu tượng trang trí | `.accessibilityHidden(true)` | nhiều View |
| Chữ đủ tương phản | màu chữ riêng đạt WCAG AA ([Tokens.swift](../CIApp/DesignSystem/Tokens.swift)) | `.secondaryText` |
| Tự kiểm tra | `try app.performAccessibilityAudit()` trong UI test (Xcode 15+) | [AccessibilityAuditTests.swift](../CIAppUITests/AccessibilityAuditTests.swift) |

Audit báo cả lỗi của control hệ thống hoặc lỗi đo sai (ví dụ đo lúc đang chạy hiệu ứng). Mỗi quy tắc bỏ qua trong
`shouldIgnore` có comment ghi lý do và bằng chứng đã thấy trên CI: bỏ qua phải hẹp và có lý do, không bỏ qua cả loại lỗi.

Ví dụ khó nhất là mục Thống kê, nằm cuối tab Máy chủ nên test phải cuộn xuống mới audit được. Để đo Dynamic Type, audit
phóng to chữ rồi đo lại; trang đã cuộn thì phần nội dung phía trên (đã cuộn qua) cũng to ra và đẩy chữ đang thấy ra khỏi
màn hình, còn chữ sát mép dưới thì nằm trong vùng mờ của iOS. Kết quả: cùng một code, mỗi lượt CI báo một nhóm chữ khác
nhau. Vì vậy màn này nằm trong `scrolledScreens`: lỗi Dynamic Type và "có thể bị cắt khi chữ to" được bỏ qua ở mọi vị
trí, vùng mờ mép dưới tính cao hơn; tương phản ở giữa màn hình vẫn làm test đỏ. Chữ của mục này được kiểm bằng mắt ở
cỡ chữ lớn nhất.

## CI kiểm chứng thế nào

- [LocalizationTests.swift](../CIAppTests/LocalizationTests.swift): app có `vi` và `en`, các chuỗi chính dịch đúng, chuỗi có tham số.
- [AccessibilityAuditTests.swift](../CIAppUITests/AccessibilityAuditTests.swift): audit từng màn hình (máy "ảnh chụp màn hình, kiểm tra trợ năng", trên iPhone 16e).
- Ảnh tiếng Anh `10`–`12`, chữ cỡ lớn `13`–`15`.
- Workflow Lint chạy `check-translations.py` mỗi PR.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Localizable.xcstrings](../CIApp/Resources/Localizable.xcstrings): tìm khoá `"Lần chạy #%lld"` và bản tiếng Anh của nó.
2. [StringLocalized.swift](../Packages/CIKit/Sources/CIShared/StringLocalized.swift): vì sao trên Windows `String(localized:)` trả nguyên câu tiếng Việt.
3. [LocalizationTests.swift](../CIAppTests/LocalizationTests.swift): đọc bản dịch từ `en.lproj` trong app đã build.
4. [AccessibilityAuditTests.swift](../CIAppUITests/AccessibilityAuditTests.swift): `performAccessibilityAudit` và `shouldIgnore`.
5. [check-translations.py](../ci/check-translations.py): kiểm tra thiếu bản dịch, sai số chỗ điền `%@`.

**Bài tập:**

1. Thêm một chuỗi mới vào một View (ví dụ chú thích dưới danh sách job) mà **không** thêm bản dịch. Chạy
   `python ci/check-translations.py`: nó báo gì? Thêm bản tiếng Anh vào `Localizable.xcstrings` rồi chạy lại.
   Gợi ý: catalog là JSON; chép cấu trúc của một khoá có sẵn.
2. Viết `Text(job.actionName)` và `Text("Đang chạy")`: chuỗi nào được dịch? Thử đổi một `Text("…")` thành
   `Text(verbatim: "…")` rồi xem ảnh tiếng Anh `10`.
   Gợi ý: `verbatim` nghĩa là "không tra bản dịch".
3. Bỏ `.accessibilityElement(children: .combine)` ở `ServiceRow` (StatusView.swift), push: VoiceOver sẽ đọc dòng đó thành mấy phần? Audit có báo không?
   Gợi ý: không phải lỗi trợ năng nào audit cũng bắt được; một số chỉ thấy khi bật VoiceOver trên máy thật.
4. Thêm một case vào `LocalizationTests` cho một chuỗi bạn vừa dịch ở bài tập 1.
   Gợi ý: xem cách test `@Test(arguments:)` liệt kê cặp (tiếng Việt, tiếng Anh).

**Tự kiểm tra:**

1. Vì sao `Text(String)` không được dịch còn `Text("…")` thì có?
2. Ngôn ngữ gốc của app là gì, và vì sao chọn vậy?
3. Kiểm tra trợ năng tự động bắt được những loại lỗi nào, không bắt được loại nào?
4. Khi nào được phép bỏ qua một lỗi audit?
