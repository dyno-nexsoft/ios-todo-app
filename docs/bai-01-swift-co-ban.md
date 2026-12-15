# Bài 1: Swift cơ bản

[Lộ trình](lo-trinh-bai-hoc.md) · [Bài 2 →](bai-02-swiftui-co-ban.md)

Swift là ngôn ngữ của mọi app Apple. Bài này học các khái niệm dùng ở khắp repo: kiểu giá trị và kiểu tham chiếu,
optional, enum có giá trị kèm theo, protocol, closure và xử lý lỗi. Toàn bộ là logic thuần, nên **chạy và test được
ngay trên Windows** bằng `swift test`, không cần Mac hay CI.

Bài 1–5 ban đầu viết trên app Todo (commit `e56035d`, đọc lại bằng `git show e56035d:TodoApp/Models/TodoLogic.swift`).
Từ Bài 8 app Todo được thay bằng app CI, nên ví dụ dưới đây lấy từ code hiện tại.

## Khái niệm và chỗ xem trong repo

| Khái niệm | Ý chính | Xem ở |
| --- | --- | --- |
| `let` / `var` | `let` không đổi được sau khi gán; ưu tiên `let` | mọi file |
| `struct` (kiểu giá trị) | gán là **sao chép**; dùng cho dữ liệu | `Job` trong [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift) |
| `class` (kiểu tham chiếu) | gán là **dùng chung một đối tượng**; dùng khi cần danh tính, vòng đời | `JobsViewModel` trong [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift) |
| Optional `T?` | có thể không có giá trị; mở bằng `if let`, `guard let`, `??` | `Job.finishedAt`, `Job.failure` |
| `enum` có giá trị kèm theo | một trong các trường hợp, mỗi trường hợp mang dữ liệu riêng | `JobState.unknown(String)`, [DeepLink.swift](../Packages/CIKit/Sources/CIShared/DeepLink.swift) |
| `switch` đầy đủ | trình biên dịch bắt phải xử lý mọi `case` | `JobState.isFinished` |
| `protocol` | "hợp đồng": kiểu nào tuân theo thì phải có các hàm đó | `CIAPI` trong [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift) |
| Closure | hàm không tên, truyền như giá trị | `filter { … }`, `map`, `sorted(by:)` trong [JobSearch.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobSearch.swift) |
| Lỗi `throws` / `try` | hàm có thể thất bại; người gọi phải `try` | `CIError` trong CIAPI.swift |
| `extension` | thêm hàm cho kiểu có sẵn | [JobFormat.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobFormat.swift) |

### Vì sao `JobState` có `case unknown(String)`

Máy chủ có thể thêm trạng thái mới sau khi app đã phát hành. Nếu enum chỉ có 5 trường hợp cố định, gặp chữ lạ thì giải mã
JSON thất bại và **cả danh sách job** không hiện. `unknown(String)` giữ nguyên chữ lạ, app vẫn chạy: một ví dụ của việc
thiết kế kiểu dữ liệu để chịu được thay đổi. Test: `keepsUnknownState` trong
[NetworkingTests.swift](../Packages/CIKit/Tests/CINetworkingTests/NetworkingTests.swift).

## Chạy thử trên Windows

```powershell
swift test --package-path Packages/CIKit --filter CIModelsTests
```

Cài Swift cho Windows: xem [Chạy unit test trên Windows](test-tren-windows.md).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift): `JobState` (enum, `switch`, giá trị kèm theo), `Job` (struct, optional).
2. [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift): `protocol CIAPI`, `enum CIError: LocalizedError`.
3. [DeepLink.swift](../Packages/CIKit/Sources/CIShared/DeepLink.swift): enum mô tả "đi tới đâu", `init?` trả `nil` khi link sai.
4. [JobSearch.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobSearch.swift): closure, `filter`, so chuỗi không dấu.
5. [ModelTests.swift](../Packages/CIKit/Tests/CIModelsTests/ModelTests.swift): cách viết test với `@Test` và `#expect`.

**Bài tập:**

1. Trong `JobState.isFinished`, chuyển `.cancelled` sang nhánh `false`, chạy `swift test --package-path Packages/CIKit`.
   Có test nào đỏ không? Nếu không, viết một test `@Test(arguments:)` khẳng định `isFinished` cho cả 6 trạng thái,
   chạy lại để thấy nó bắt được lỗi, rồi trả code về như cũ.
   Gợi ý: `switch` chỉ bắt *thiếu* case, không bắt *xếp nhầm* case; phần đó phải nhờ test.
2. Thêm một case `paused` vào `JobState` (cả `init(from:)` và `rawValue`). Biên dịch: trình biên dịch chỉ ra những `switch`
   nào phải sửa? Sửa hết rồi chạy lại test.
   Gợi ý: tìm `switch` trên `JobState` bằng `git grep "case .cancelled"`.
3. Viết một test mới trong `ModelTests.swift`: giải mã JSON có `"state": "paused"` (trước bài tập 2) và kiểm tra kết quả là
   `.unknown("paused")`.
   Gợi ý: xem cách `keepsUnknownState` dựng JSON.
4. Đổi `Job` từ `struct` thành `class` (chỉ để thử, đừng commit). Đọc lỗi biên dịch: những chỗ nào dựa vào việc `Job` là
   kiểu giá trị (`Hashable`, `Sendable`)?
   Gợi ý: kiểu tham chiếu dùng chung giữa nhiều luồng không còn tự động an toàn.

**Tự kiểm tra:**

1. Khi nào dùng `struct`, khi nào dùng `class`?
2. `if let`, `guard let` và `??` khác nhau thế nào?
3. Vì sao `switch` trên enum không cần `default`, và lợi gì khi không viết `default`?
4. `throws` khác trả về optional ở điểm nào?
