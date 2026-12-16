# Bài 3: Lưu dữ liệu (SwiftData, UserDefaults, Keychain)

[← Bài 2](bai-02-swiftui-co-ban.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 4 →](bai-04-mvvm-va-test.md)

App cần nhớ dữ liệu sau khi tắt. iOS có ba chỗ lưu chính, mỗi chỗ cho một loại dữ liệu:

| Lưu ở đâu | Dùng cho | Trong repo |
| --- | --- | --- |
| **SwiftData** (cơ sở dữ liệu) | nhiều bản ghi có cấu trúc, cần truy vấn, sắp xếp | Todo (Bài 3); job và log offline ([Bài 15](bai-15-swiftdata-offline.md)) |
| **UserDefaults** / `@AppStorage` | vài lựa chọn nhỏ: chế độ màu, các công tắc trong Cài đặt (tab đang mở thì lưu theo từng cửa sổ bằng `@SceneStorage`, xem [Bài 30](bai-30-khoi-phuc-trang-thai.md)) | [AppAppearance.swift](../CIApp/App/AppAppearance.swift), [RootView.swift](../CIApp/App/RootView.swift) |
| **Keychain** | bí mật: mật khẩu, API key (được mã hoá, không nằm trong bản sao lưu thường) | [KeychainStore.swift](../CIApp/Networking/KeychainStore.swift) ([Bài 8](bai-08-app-ci-rest-api.md)) |

Quy tắc: **không bao giờ** để API key trong UserDefaults, file, URL hay log.

## SwiftData trong app Todo

```powershell
git show e56035d:TodoApp/Models/TodoItem.swift
git show e56035d:TodoApp/App/TodoApp.swift
```

| Bước | Code | Ý nghĩa |
| --- | --- | --- |
| Khai báo model | `@Model final class TodoItem` | mỗi thuộc tính thành một cột; model là `class` |
| Tạo kho | `ModelContainer(for: TodoItem.self, configurations: …)` trong `App.init` | một kho cho cả app |
| Đưa kho cho View | `.modelContainer(container)` | View con lấy `modelContext` qua `@Environment` |
| Đọc | `@Query(sort: \TodoItem.createdAt) var todos` | tự cập nhật khi dữ liệu đổi |
| Thêm, xoá | `context.insert(…)`, `context.delete(…)` | tự lưu (autosave) |
| Test, UI test | `ModelConfiguration(isStoredInMemoryOnly: true)` | mỗi lần chạy bắt đầu từ kho rỗng, không đụng dữ liệu thật |

Trong app hiện tại, SwiftData nằm sau protocol `OfflineStore` ([OfflineStore.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift)):
logic dùng protocol, nên test trên Windows dùng bản lưu trong bộ nhớ, còn CI test bản SwiftData thật
([OfflineSwiftDataTests.swift](../CIAppTests/OfflineSwiftDataTests.swift)) bằng **cùng một bộ test**
([OfflineStoreContract.swift](../Packages/CIKit/Tests/CIFeaturesTests/OfflineStoreContract.swift)).

## Giới hạn trên Windows

SwiftData, UserDefaults của app và Keychain chỉ có trên nền tảng Apple. Trên Windows chỉ test được logic quanh chúng (qua
protocol); phần lưu thật chạy trên CI.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. `TodoItem.swift`, `TodoApp.swift` ở commit `e56035d`: `@Model`, `ModelContainer`, bộ nhớ tạm khi UI test.
2. [AppAppearance.swift](../CIApp/App/AppAppearance.swift) và [RootView.swift](../CIApp/App/RootView.swift): `@AppStorage` với enum `RawRepresentable`.
3. [KeychainStore.swift](../CIApp/Networking/KeychainStore.swift): `SecItemCopyMatching` (đọc), `SecItemUpdate` rồi `SecItemAdd` (ghi), `SecItemDelete` (xoá).
4. [OfflineStore.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift) và [SwiftDataOfflineStore.swift](../CIApp/Offline/SwiftDataOfflineStore.swift): giấu SwiftData sau protocol.
5. [OfflineStoreContract.swift](../Packages/CIKit/Tests/CIFeaturesTests/OfflineStoreContract.swift): một bộ test cho hai cách lưu.

**Bài tập:**

1. Đổi `rawValue` của một case trong `AppAppearance` (ví dụ `"dark"` thành `"toi"`), push: `AppAppearanceTests.rawValuesAreStable`
   trong [AppShellTests.swift](../CIAppTests/AppShellTests.swift) đỏ. Vì sao đổi `rawValue` làm người dùng cũ mất lựa chọn?
   Gợi ý: UserDefaults lưu chuỗi, không lưu enum.
2. Thêm một lựa chọn mới lưu bằng `@AppStorage` (ví dụ "hiện số job ở tiêu đề"), có công tắc trong Cài đặt. Xem ảnh `07-cai-dat`.
   Gợi ý: đặt tên khoá trong một hằng số, đừng gõ chuỗi hai lần.
3. Trong `OfflineStoreContract`, viết thêm một kiểm tra (ví dụ lưu hai lần cùng job thì không bị nhân đôi) và chạy
   `swift test --package-path Packages/CIKit --filter OfflineCacheTests` trên Windows; CI chạy cùng kiểm tra cho SwiftData.
   Gợi ý: xem cách `savesJobsInOrder` được gọi từ cả hai nơi.
4. Tìm trong repo xem API key có bao giờ được ghi vào UserDefaults hay log không (`git grep -n "apiKey"`).
   Gợi ý: chỉ `KeychainStore` và header HTTP được thấy nó.

**Tự kiểm tra:**

1. Dữ liệu nào để ở UserDefaults, dữ liệu nào ở Keychain, dữ liệu nào ở SwiftData?
2. Vì sao UI test dùng kho trong bộ nhớ?
3. `@Query` khác việc tự gọi `fetch` ở điểm nào?
4. Vì sao giấu SwiftData sau một protocol lại giúp test trên Windows?
