# Bài 4: MVVM và viết test

[← Bài 3](bai-03-luu-du-lieu.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 5 →](bai-05-he-sinh-thai-va-ci.md)

Nếu logic (lọc, kiểm tra dữ liệu nhập, gọi mạng) nằm trong View, muốn test thì phải bật cả giao diện. **MVVM** tách app
thành ba phần để logic test được độc lập:

| Phần | Việc | Trong repo |
| --- | --- | --- |
| **Model** | dữ liệu thuần (`struct`, `Codable`) | [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift) |
| **ViewModel** | trạng thái của màn hình và hành động (tải, lọc, huỷ job); không `import SwiftUI` | [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift) |
| **View** | chỉ hiển thị ViewModel và gọi hàm của nó | [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift) |

Bước đầu của ý này nhỏ hơn cả ViewModel: một hàm thuần tách khỏi View. Ví dụ `JobFormat.withoutLeadingSymbol` bỏ ký hiệu
đầu dòng ("✅ Succeeded" → "Succeeded") trước khi `JobRow` hiển thị; vì nó không đụng tới giao diện, test chỉ cần gọi hàm
và so kết quả (`JobFormatTests` trong [FeatureTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeatureTests.swift)).

## Các mảnh ghép

- `@Observable` (iOS 17): View đọc thuộc tính nào thì chỉ vẽ lại khi thuộc tính đó đổi.
- `@MainActor`: ViewModel đổi trạng thái trên main thread, an toàn cho UI (Swift 6 kiểm tra lúc biên dịch).
- **Dependency Injection**: ViewModel nhận `any CIAPI` qua `init`. App truyền client HTTP thật, test truyền máy chủ giả
  `DemoCIServer`: không cần mạng, kết quả luôn như nhau.

## Ba loại test trong repo

| Loại | Công cụ | Chạy ở đâu | Ví dụ |
| --- | --- | --- | --- |
| Unit test logic | Swift Testing (`@Test`, `#expect`, `#require`) | **Windows** (`swift test`) và CI | `ViewModelTests` trong [FeatureTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeatureTests.swift) |
| Unit test cần iOS | Swift Testing, host là app | CI | [CIAppTests/](../CIAppTests/) |
| UI test | XCTest (`XCUIApplication`, bấm, gõ, chờ) | CI | [CIAppUITests.swift](../CIAppUITests/CIAppUITests.swift) |

`@Test(arguments: [...])` chạy cùng một test với nhiều đầu vào, mỗi đầu vào báo kết quả riêng. UI test tìm phần tử bằng
`accessibilityIdentifier` (tên cố định trong [AccessibilityID.swift](../Packages/CIKit/Sources/CIShared/AccessibilityID.swift)),
không bằng chữ hiển thị, nên đổi ngôn ngữ không làm hỏng test.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [JobFormat.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobFormat.swift) và `JobFormatTests` trong [FeatureTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeatureTests.swift): hàm thuần và test đầu tiên với `@Test(arguments:)`, mỗi cặp đầu vào/kết quả là một trường hợp.
2. [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift): protocol để thay máy chủ thật bằng máy chủ giả.
3. [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift): `@Observable`, `@MainActor`, `load()`, `loadMoreIfNeeded`.
4. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): View giữ ViewModel bằng `@State` và chỉ gọi hàm của nó.
5. [FeatureTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeatureTests.swift): `ViewModelTests` dùng `DemoCIServer`.
6. [CIAppUITests.swift](../CIAppUITests/CIAppUITests.swift) và [UITestCase.swift](../CIAppUITests/Support/UITestCase.swift): UI test các luồng chính.

**Bài tập:**

1. Trong `ViewModelTests.loadsFirstPageThenMore`, đổi `pageSize: 30` thành `20` rồi chạy
   `swift test --package-path Packages/CIKit --filter ViewModelTests`. Sửa các con số mong đợi cho đúng.
   Gợi ý: máy chủ giả có tổng cộng 48 job.
2. Thêm vào `JobsViewModel` một thuộc tính tính toán `failedCount` (số job lỗi đang có), viết test cho nó với `DemoCIServer`.
   Gợi ý: thuộc tính tính toán của `@Observable` cũng làm View vẽ lại khi `jobs` đổi.
3. Cố ý làm hỏng: trong `JobList.appendPage` ([JobList.swift](../Packages/CIKit/Sources/CIModels/JobList.swift)), bỏ bước
   lọc job đã có (`page.filter { … }`). Chạy test: `JobListTests.appendsPageWithoutDuplicates` đỏ. Vì sao máy chủ có thể trả
   lại job đã có khi cuộn (job mới được thêm vào đầu danh sách trong lúc đang cuộn)?
   Gợi ý: logic nhỏ, thuần như `appendPage` tách khỏi ViewModel thì test rất dễ.
4. Viết một UI test mới trong `CIAppUITests.swift`: mở demo, chọn bộ lọc "Thành công", kiểm tra không còn job lỗi. Push và xem
   kết quả trên CI.
   Gợi ý: dựa theo `testFilterShowsOnlyFailedJobs`.

**Tự kiểm tra:**

1. Vì sao ViewModel không nên `import SwiftUI`?
2. Dependency Injection giúp gì cho test?
3. Khi nào viết unit test, khi nào viết UI test?
4. Vì sao UI test tìm nút bằng identifier?
