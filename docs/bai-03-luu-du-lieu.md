# Bài 3: Lưu dữ liệu (SwiftData, UserDefaults, Keychain)

[← Bài 2](bai-02-swiftui-co-ban.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 4 →](bai-04-mvvm-va-test.md)

App cần nhớ dữ liệu sau khi tắt. iOS có ba chỗ lưu chính, mỗi chỗ cho một loại dữ liệu:

| Lưu ở đâu | Dùng cho | Trong repo |
| --- | --- | --- |
| **SwiftData** (cơ sở dữ liệu) | nhiều bản ghi có cấu trúc, cần truy vấn, sắp xếp | job và log đã xem, để mở lại khi mất mạng ([SwiftDataOfflineStore.swift](../CIApp/Offline/SwiftDataOfflineStore.swift), học sâu ở [Bài 15](bai-15-swiftdata-offline.md)) |
| **UserDefaults** / `@AppStorage` | vài lựa chọn nhỏ: chế độ màu, các công tắc trong Cài đặt (tab đang mở thì lưu theo từng cửa sổ bằng `@SceneStorage`, xem [Bài 30](bai-30-khoi-phuc-trang-thai.md)) | [AppAppearance.swift](../CIApp/App/AppAppearance.swift), [RootView.swift](../CIApp/App/RootView.swift) |
| **Keychain** | bí mật: mật khẩu, API key (được mã hoá, không nằm trong bản sao lưu thường) | [KeychainStore.swift](../CIApp/Networking/KeychainStore.swift) ([Bài 8](bai-08-app-ci-rest-api.md)) |

Quy tắc: **không bao giờ** để API key trong UserDefaults, file, URL hay log.

## SwiftData trong app

App lưu danh sách job và phần cuối log đã xem, để lần sau mở app khi mất mạng vẫn thấy dữ liệu cũ. Toàn bộ nằm trong
[SwiftDataOfflineStore.swift](../CIApp/Offline/SwiftDataOfflineStore.swift):

| Bước | Code trong app | Ý nghĩa |
| --- | --- | --- |
| Khai báo model | `@Model final class CachedJobRecord`, `CachedLogRecord` | mỗi thuộc tính thành một cột, mỗi object một dòng; model là `class` |
| Tạo kho | `ModelContainer(for: CachedJobRecord.self, CachedLogRecord.self, configurations: …)` trong `makeStore` | một kho cho cả app, tạo lúc khởi động (`forLaunch`) |
| Lấy "phiên làm việc" | `container.mainContext` (gắn `@MainActor`) | mọi đọc, ghi đi qua `ModelContext` |
| Đọc có điều kiện | `FetchDescriptor(predicate: #Predicate { $0.server == server }, sortBy: [SortDescriptor(\.position)])` | `#Predicate` được dịch thành câu truy vấn, chỉ lấy dòng của máy chủ đang dùng |
| Thêm, xoá, lưu | `context.insert(…)`, `context.delete(…)`, `try context.save()` | `mainContext` tự lưu sau một lúc; app gọi `save` ngay để tắt đột ngột cũng không mất |
| Test, UI test | `ModelConfiguration(isStoredInMemoryOnly: true)` (`inMemory()`, khi có `LaunchArgument.uiTesting`) | mỗi lần chạy bắt đầu từ kho rỗng, không đụng dữ liệu thật |

**Model không ra khỏi kho.** `CachedJobRecord` là `class` và không `Sendable`, nên chỉ dùng bên trong
`SwiftDataOfflineStore`; khi trả ra ngoài, nó đổi sang struct `Job` (lưu dạng JSON trong cột `payload`, xem
`OfflineCodec`). Phần còn lại của app không biết SwiftData tồn tại.

**Còn `@Query`?** Trong app chỉ có SwiftData mà View đọc trực tiếp, cách ngắn nhất là `@Query(sort: …) var items` ngay
trong View: dữ liệu đổi thì View tự vẽ lại. App này không dùng `@Query`, vì dữ liệu offline đi qua protocol
`OfflineStore` ([OfflineStore.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift)) để logic chạy và
test được trên Windows: test trên Windows dùng bản lưu trong bộ nhớ, còn CI test bản SwiftData thật
([OfflineSwiftDataTests.swift](../CIAppTests/OfflineSwiftDataTests.swift)) bằng **cùng một bộ test**
([OfflineStoreContract.swift](../Packages/CIKit/Tests/CIFeaturesTests/OfflineStoreContract.swift)).

## Giới hạn trên Windows

SwiftData, UserDefaults của app và Keychain chỉ có trên nền tảng Apple. Trên Windows chỉ test được logic quanh chúng (qua
protocol); phần lưu thật chạy trên CI.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [SwiftDataOfflineStore.swift](../CIApp/Offline/SwiftDataOfflineStore.swift): `@Model`, `ModelContainer`, `FetchDescriptor` với `#Predicate`, bộ nhớ tạm khi UI test (`forLaunch`).
2. [AppAppearance.swift](../CIApp/App/AppAppearance.swift) và [RootView.swift](../CIApp/App/RootView.swift): `@AppStorage` với enum `RawRepresentable`.
3. [KeychainStore.swift](../CIApp/Networking/KeychainStore.swift): `SecItemCopyMatching` (đọc), `SecItemUpdate` rồi `SecItemAdd` (ghi), `SecItemDelete` (xoá).
4. [OfflineStore.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift): protocol giấu SwiftData, và bản lưu trong bộ nhớ dùng khi test trên Windows.
5. [OfflineStoreContract.swift](../Packages/CIKit/Tests/CIFeaturesTests/OfflineStoreContract.swift): một bộ test cho hai cách lưu.

**Bài tập:**

1. Đổi `rawValue` của một case trong `AppAppearance` (ví dụ `"dark"` thành `"toi"`), push: `AppAppearanceTests.rawValuesAreStable`
   trong [AppShellTests.swift](../CIAppTests/AppShellTests.swift) đỏ. Vì sao đổi `rawValue` làm người dùng cũ mất lựa chọn?
   Gợi ý: UserDefaults lưu chuỗi, không lưu enum.
2. Thêm một lựa chọn mới lưu bằng `@AppStorage` (ví dụ "hiện số job ở tiêu đề"), có công tắc trong Cài đặt. Xem ảnh `07-cai-dat`.
   Gợi ý: đặt tên khoá trong một hằng số, đừng gõ chuỗi hai lần.
3. Trong `OfflineStoreContract`, viết thêm một kiểm tra (ví dụ lưu hai lần cùng job thì không bị nhân đôi) và chạy
   `swift test --package-path Packages/CIKit --filter InMemoryOfflineStoreTests` trên Windows (suite gọi `OfflineStoreContract`, nằm trong `OfflineCacheTests.swift`; `--filter` lọc theo tên suite/test, không theo tên file); CI chạy cùng kiểm tra cho SwiftData.
   Gợi ý: xem cách `savesJobsInOrder` được gọi từ cả hai nơi.
4. Tìm trong repo xem API key có bao giờ được ghi vào UserDefaults hay log không (`git grep -n "apiKey"`).
   Gợi ý: chỉ `KeychainStore` và header HTTP được thấy nó.

**Tự kiểm tra:**

1. Dữ liệu nào để ở UserDefaults, dữ liệu nào ở Keychain, dữ liệu nào ở SwiftData?
2. Vì sao UI test dùng kho trong bộ nhớ?
3. `@Query` khác việc tự gọi `context.fetch(FetchDescriptor…)` ở điểm nào? Vì sao app này chọn cách sau?
4. Vì sao giấu SwiftData sau một protocol lại giúp test trên Windows?
