# Bài 15: Xem offline bằng SwiftData

[← Bài 14](bai-14-live-activities.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 16 →](bai-16-swift-charts.md)

Mở app là thấy ngay danh sách job của lần trước, không phải chờ máy chủ. Ra khỏi mạng nội bộ (đi về nhà, mất Wi-Fi) vẫn xem được danh sách và log của những job vừa xem, kèm dòng báo **"Đang xem dữ liệu lưu lúc 14:05"**.

App lưu một bản sao nhỏ xuống iPhone bằng **SwiftData**, framework lưu trữ của Apple (iOS 17+). Đây chỉ là bản sao để xem tạm: máy chủ vẫn là nơi giữ dữ liệu thật, nên mất bản sao thì app tải lại, không mất gì.

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Logic thuần | `Packages/CIKit/Sources/CIFeatures/Offline/OfflineCachePolicy.swift` | Khoá theo máy chủ, chọn job cần giữ, cắt log, chọn log cần xoá. Không import SwiftData |
| Protocol + bản trong RAM | `Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift` | `OfflineStore` (protocol), `OfflineCache` (kho của **một** máy chủ), `InMemoryOfflineStore` (cho test, Preview) |
| Bản SwiftData | `CIApp/Offline/SwiftDataOfflineStore.swift` | Hai model `@Model`, đọc ghi bằng `mainContext`, tạo container lúc khởi động |
| Nối vào app | `CIApp/App/ServerStore.swift` | Giữ `OfflineStore`, đưa `offlineCache` của máy chủ đang kết nối cho các màn hình, xoá dữ liệu máy chủ cũ |
| Danh sách, log | `Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift`, `Packages/CIKit/Sources/CIFeatures/JobDetail/LogViewModel.swift` | Hiện dữ liệu đã lưu trước, tải mới sau, lưu lại khi tải xong |
| Dòng báo | `OfflineBanner` (trong `CIApp/Features/Jobs/JobComponents.swift`) | "Đang xem dữ liệu lưu lúc …" thay cho dòng lỗi khi đang xem bản đã lưu |
| Cài đặt | `CIApp/Features/Settings/SettingsView.swift` | Mục **Dữ liệu offline**: số job, số log, dung lượng, nút **Xoá dữ liệu đã lưu** |

## SwiftData: bốn khái niệm

### `@Model`: một bảng trong cơ sở dữ liệu

```swift
@Model
final class CachedJobRecord {
    var server: String      // khoá của máy chủ
    var jobID: String
    var position: Int       // 0 = mới nhất
    var payload: Data       // cả Job dạng JSON
    var savedAt: Date
    init(...) { ... }
}
```

Macro `@Model` biến một `class` bình thường thành thứ SwiftData lưu được: mỗi thuộc tính là một cột, mỗi object là một dòng. Bên dưới SwiftData dùng SQLite (giống Core Data), nhưng bạn không phải viết SQL hay file `.xcdatamodeld`.

Model phải là `class`, không phải `struct`: SwiftData theo dõi từng object để biết object nào vừa đổi, cần ghi lại.

### `ModelContainer`: cơ sở dữ liệu

```swift
let configuration = ModelConfiguration("OfflineCache", isStoredInMemoryOnly: false,
                                       groupContainer: .none, cloudKitDatabase: .none)
let container = try ModelContainer(for: CachedJobRecord.self, CachedLogRecord.self,
                                   configurations: configuration)
```

Container quản lý file cơ sở dữ liệu và danh sách model (schema). App tạo **một** container lúc khởi động (`SwiftDataOfflineStore.forLaunch`) và giữ nó suốt đời app.

`ModelConfiguration` nói lưu ở đâu:

- `isStoredInMemoryOnly: true`: chỉ trong RAM, đóng app là mất. Dùng cho unit test và UI test.
- `groupContainer: .none`: mặc định (`.automatic`) SwiftData đặt file vào **App Group** đầu tiên của app. App này có App Group cho widget (Bài 11), nhưng widget không cần job đã lưu, nên để file trong thư mục riêng của app.
- `cloudKitDatabase: .none`: không đồng bộ qua iCloud.

### `ModelContext`: nơi đọc và ghi

```swift
let context = container.mainContext
let records = try context.fetch(FetchDescriptor<CachedJobRecord>(
    predicate: #Predicate<CachedJobRecord> { $0.server == server },
    sortBy: [SortDescriptor(\CachedJobRecord.position)]))
context.insert(CachedJobRecord(...))
context.delete(record)
try context.save()
```

- `fetch` đọc theo điều kiện. `#Predicate` là macro: điều kiện viết bằng Swift được dịch thành câu truy vấn SQL, nên SQLite lọc giúp, không phải đọc hết rồi lọc trong app. Giá trị đưa vào predicate phải là biến cục bộ hoặc tham số (`server`), không đọc thẳng thuộc tính của `self`.
- `insert`, `delete`, sửa thuộc tính của object: thay đổi nằm trong context, `save()` mới ghi xuống file. `mainContext` có **autosave** (tự lưu sau một lúc), nhưng app vẫn gọi `save()` ngay: UI test đóng app ngay sau khi danh sách hiện ra, chờ autosave thì có thể chưa kịp ghi.

### Migration: khi model thay đổi

Bản app mới thêm hay bớt thuộc tính của `@Model` thì file cơ sở dữ liệu cũ trên iPhone không còn khớp. SwiftData tự chuyển đổi những thay đổi đơn giản (thêm thuộc tính có giá trị mặc định hoặc Optional, bỏ thuộc tính): gọi là **lightweight migration**. Thay đổi phức tạp hơn (đổi kiểu, tách một model thành hai) thì phải khai báo từng phiên bản bằng `VersionedSchema` và cách chuyển giữa chúng bằng `SchemaMigrationPlan`.

App này chọn cách đơn giản hơn, hợp với **dữ liệu chỉ là bản sao**: không mở được file (hỏng, hoặc model đổi mà không chuyển được) thì xoá file rồi tạo lại (`SwiftDataOfflineStore.onDisk`). Lần mở app sau, danh sách tải lại từ máy chủ. Dữ liệu người dùng tự nhập (ghi chú, cài đặt) thì không được làm vậy: phải viết migration.

## Vì sao lưu như thế này

### Mỗi máy chủ một kho, trong cùng một file

Mọi bản ghi đều có cột `server`: `"demo"` cho máy chủ giả lập, `"server:https://ten-may.local:8443"` cho máy chủ thật (`OfflineServerKey`). `ServerStore` tạo `OfflineCache` gắn sẵn khoá của máy chủ đang kết nối và đưa cho ViewModel. ViewModel không biết khoá là gì, nên không thể đọc nhầm job của máy chủ khác.

Ngắt kết nối hay đổi máy chủ thì `ServerStore` xoá dữ liệu của mọi máy chủ khác máy chủ mới (`removeAll(except:)`). Đổi API key thì vẫn là máy chủ đó, dữ liệu giữ nguyên.

Đã xoá khi đổi máy chủ, sao còn cần khoá? Để chắc chắn: app có thể bị tắt giữa chừng lúc đang xoá, hoặc một màn hình cũ còn chạy thêm một nhịp làm mới sau khi đổi máy chủ. Có khoá thì những bản ghi sót lại đó không bao giờ hiện ra ở máy chủ mới.

Cách khác là **mỗi máy chủ một file** cơ sở dữ liệu. Cách đó tách bạch hơn nhưng phải mở, đóng container mỗi lần đổi máy chủ, và xoá file SQLite (kèm `-wal`, `-shm`) trong lúc container có thể còn mở. Một file với cột `server` đơn giản hơn, mà vẫn tách được dữ liệu.

### Lưu cả `Job` dạng JSON

`Job` có 17 trường, trong đó có `[String: JSONValue]` và enum có giá trị đi kèm (`JobState.unknown("paused")`). Tách từng trường thành cột thì phải viết lại model SwiftData mỗi khi máy chủ thêm trường. App chỉ cần đọc lại cả danh sách theo đúng thứ tự, không cần lọc theo trạng thái trong cơ sở dữ liệu, nên mỗi job lưu thành một dòng: vài cột để tìm (`server`, `jobID`, `position`) và cả `Job` mã hoá JSON trong `payload` (`OfflineCodec`).

### Giới hạn dung lượng

| Giới hạn | Giá trị (`OfflineCachePolicy`) | Vì sao |
| --- | --- | --- |
| Số job | 100 | Trang đầu là 30 job; cuộn thêm vài trang thì lưu tới 100 |
| Số log | 10 job xem gần nhất | Xem lại một log thì nó thành mới nhất; log cũ nhất bị xoá |
| Mỗi log | 64 KB cuối | Lỗi build thường nằm ở cuối. Cắt ở đầu một dòng, không cắt giữa ký tự tiếng Việt hay emoji |
| Ghi danh sách | tối đa mỗi 30 giây khi tự làm mới | Danh sách tự làm mới mỗi 5 giây; không ghi lại nếu không có gì đổi |

Danh sách đang lọc (ví dụ chỉ job lỗi) thì không lưu: đó không phải toàn cảnh máy chủ. Ngược lại, bộ lọc và ô tìm kiếm chạy được trên bản đã lưu khi mất mạng ([Bài 17](bai-17-tim-kiem-va-chia-se.md)).

## Stale-while-revalidate

"Hiện bản cũ trong lúc kiểm tra bản mới":

1. Mở tab Job: `JobsViewModel.load()` đọc danh sách đã lưu và hiện ngay, ghi nhớ lúc lưu vào `cachedAt`.
2. Cùng lúc gọi máy chủ. Thành công thì thay bằng danh sách mới, `cachedAt = nil`, rồi lưu lại.
3. Lỗi (mất mạng) thì giữ danh sách đã lưu. Có `cachedAt` và có lỗi: View hiện `OfflineBanner` "Đang xem dữ liệu lưu lúc …" thay cho dòng lỗi thường.
4. Vòng tự làm mới 5 giây vẫn chạy. Có mạng lại thì danh sách mới thay bản đã lưu, dòng báo tự mất.

Log làm tương tự (`LogViewModel`): hiện log đã lưu, rồi đọc lại từ đầu. Rời màn hình log (hoặc job xong) thì lưu phần cuối của log vừa xem.

## Swift 6: model SwiftData không `Sendable`

`ModelContainer` là `Sendable` (đưa qua các luồng được), còn `ModelContext` và các object `@Model` thì **không**: chỉ được dùng trên đúng luồng (actor) đã tạo hay đọc ra chúng. Swift 6 kiểm tra điều này lúc biên dịch.

Có hai cách làm đúng:

1. **Chỉ dùng trên main actor.** `container.mainContext` được gắn `@MainActor`. `SwiftDataOfflineStore` và protocol `OfflineStore` cũng gắn `@MainActor`, giống các ViewModel gọi nó. Object `@Model` không bao giờ rời lớp lưu trữ: trả ra ngoài là `Job`, `CachedJobs`, `CachedLog`, các struct `Sendable`.
2. **`@ModelActor`**: macro biến một `actor` thành nơi có `ModelContext` riêng chạy ngoài main thread. Đi qua ranh giới actor chỉ được dùng giá trị `Sendable`, như `PersistentIdentifier` (mã của một bản ghi) hoặc struct tự định nghĩa.

App chọn cách 1: dữ liệu nhỏ (100 job, 10 log × 64 KB), đọc ghi mất vài mili giây, và code đơn giản hơn nhiều. Khi dữ liệu lớn (hàng chục nghìn bản ghi, nhập file lớn) thì chuyển sang `@ModelActor` để không làm giật giao diện.

## View không gọi SwiftData

View và ViewModel chỉ biết protocol `OfflineStore` (qua `OfflineCache`), giống như chỉ biết `CIAPI` mà không biết HTTP. App không dùng `@Query` hay `.modelContainer(...)` của SwiftUI:

- ViewModel test được trên Windows với `InMemoryOfflineStore` (`swift test`), không cần SwiftData.
- Logic chọn job, cắt log nằm ở `OfflineCachePolicy`, dùng chung cho cả hai bản lưu trữ.
- Đổi cách lưu (file JSON, SQLite trực tiếp) chỉ phải viết một class mới, không sửa màn hình nào.

## Test

| Test | Ở đâu | Kiểm tra gì |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/OfflineCacheTests.swift` | Windows và CI | Khoá máy chủ, giới hạn, cắt log, mã hoá `Job`; `InMemoryOfflineStore`; ViewModel khi có mạng và khi mất mạng |
| `CIAppTests/OfflineSwiftDataTests.swift` | Chỉ CI macOS | Cùng các bài kiểm tra `OfflineStoreContract` với bản SwiftData (container trong RAM), đổi máy chủ thì xoá dữ liệu cũ |
| `CIAppUITests/OfflineCacheTests.swift` | Chỉ CI macOS | Mở demo → đóng app → mở lại khi mất mạng: danh sách và log vẫn hiện, có dòng báo (ảnh `25-offline`); nút xoá trong Cài đặt |

UI test cần các test không ảnh hưởng nhau, nên khi có `LaunchArgument.uiTesting`, bộ nhớ offline chỉ nằm trong RAM (`isStoredInMemoryOnly: true`). Nhưng test "đóng app rồi mở lại" cần dữ liệu còn sau khi đóng app. Test đó mở app với `LaunchArgument.offlineStore`:

- `fresh`: file riêng của UI test (`OfflineCache-UITesting`, không đụng dữ liệu thật), xoá sạch lúc mở app.
- `reuse`: cùng file đó, giữ dữ liệu của lần mở trước.

Thêm `LaunchArgument.offline` thì máy chủ giả lập ném lỗi mất mạng cho mọi yêu cầu, cùng dạng lỗi `HTTPCIClient` ném khi URLSession báo không có mạng. Lúc đó những gì hiện trên màn hình chắc chắn đọc từ bộ nhớ offline.

**CI kiểm tra bài này thế nào:** máy `flows` chạy `OfflineSwiftDataTests` (CIAppTests) và ba UI test trong `CIAppUITests/OfflineCacheTests.swift`: `testJobListAvailableOfflineAfterRelaunch` (chụp ảnh `docs/screenshots/25-offline.png`), `testViewedLogAvailableOfflineAfterRelaunch`, `testSettingsShowsAndClearsSavedData`. Ảnh 25 được đăng vào comment của PR.

## Giới hạn

- Chỉ lưu danh sách "Tất cả" và log đã mở. Chi tiết job xem offline là bản lấy từ danh sách đã lưu.
- Danh sách đã lưu không có con trỏ trang sau: cuộn tới cuối thì phải chờ có mạng mới tải thêm được.
- Khi tự làm mới, danh sách được ghi lại tối đa mỗi 30 giây: đóng app ngay sau khi một job đổi trạng thái thì lần mở sau có thể thấy trạng thái cũ vài giây, tới khi tải được bản mới.
- Nút **Xoá dữ liệu đã lưu** xoá bản sao trên máy. Danh sách đang hiện trong tab Job vẫn còn, và được lưu lại ở lần tải mới tiếp theo (kéo để làm mới, mở lại app). Muốn không lưu nữa thì ngắt kết nối.
- **Trên Windows** chỉ chạy được phần thuần và bản trong RAM (`swift test`); SwiftData chỉ có trên nền tảng Apple, nên `SwiftDataOfflineStore` chỉ được biên dịch và test trên CI macOS. Không cần iPhone thật hay tài khoản Apple trả phí: UI test trên Simulator đã giả lập được "mất mạng". Muốn thử cảm giác thật (tắt Wi-Fi) thì cài lên iPhone ([Cài lên iPhone](cai-len-iphone.md)).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [OfflineCachePolicy.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineCachePolicy.swift): `OfflineServerKey.server`, `jobsToKeep`, `logTail` (cắt theo byte mà không cắt giữa ký tự), `shouldSaveJobs`.
2. [OfflineStore.swift](../Packages/CIKit/Sources/CIFeatures/Offline/OfflineStore.swift): protocol `OfflineStore`, `OfflineCache` gắn sẵn khoá máy chủ, `InMemoryOfflineStore`.
3. [SwiftDataOfflineStore.swift](../CIApp/Offline/SwiftDataOfflineStore.swift): hai `@Model`, `FetchDescriptor` + `#Predicate`, `forLaunch` / `onDisk` (mở không được thì xoá file).
4. [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift): `load()` gọi `showCachedJobsIfEmpty()` trước khi hỏi máy chủ, `cachedAt`, `saveToCache(force:)`.
5. [ServerStore.swift](../CIApp/App/ServerStore.swift): tạo `OfflineCache` cho máy chủ đang kết nối, `removeAll(except:)` khi đổi máy chủ.
6. [OfflineStoreContract.swift](../Packages/CIKit/Tests/CIFeaturesTests/OfflineStoreContract.swift): một bộ kiểm tra dùng cho cả bản RAM lẫn bản SwiftData.

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `OfflineServerKey.server(_:)` bỏ `.lowercased()`, chạy `swift test --package-path Packages/CIKit`. Test `sameServerWithDifferentSpellingSharesKey` phải đỏ.
   Gợi ý: nghĩ xem người dùng gõ `CI.local` hôm nay và `ci.local` hôm sau thì dữ liệu đã lưu đi đâu.
2. **Đổi giới hạn ghi.** Đổi `minimumJobSaveInterval` từ 30 thành 90 giây. Test `throttlesAutomaticJobSaves` đỏ; sửa test cho khớp giới hạn mới.
   Gợi ý: hàm `day(_:)` trong `OfflineStoreContract.swift` tính bằng **phút**, không phải ngày.
3. **Mở rộng.** Coi `https://ci.local:443` và `https://ci.local` là một máy chủ. Viết test mới trong `OfflineServerKeyTests` trước (đỏ), rồi sửa `OfflineServerKey.server` cho xanh; ba test khoá cũ phải vẫn xanh.
   Gợi ý: `URLComponents(url:resolvingAgainstBaseURL:)` cho đọc và xoá `port`; chỉ bỏ cổng khi nó là cổng mặc định của `scheme`.
4. **Xem CI bắt lỗi.** Trong `JobsViewModel.load()` tạm xoá dòng `showCachedJobsIfEmpty()`. Trên Windows `showsCachedJobsWhenOffline` đỏ. Đẩy nhánh lên: UI test `testJobListAvailableOfflineAfterRelaunch` trên máy `flows` cũng đỏ và ảnh `25-offline` không được chụp.
   Gợi ý: đọc thông báo lỗi trong tóm tắt CI ("Danh sách đã lưu không hiện khi mất mạng"), rồi trả lại dòng đã xoá.

**Tự kiểm tra:**

1. Vì sao model SwiftData phải là `class` chứ không phải `struct`?
2. `mainContext` có autosave, sao app vẫn gọi `save()` ngay?
3. Đã xoá dữ liệu khi đổi máy chủ, sao mọi bản ghi vẫn cần cột `server`?
4. Khi nào nên dùng `@ModelActor` thay vì chỉ dùng `mainContext` trên main actor?
5. Vì sao app này được phép "xoá file rồi tạo lại" thay cho viết migration?

<details>
<summary>Gợi ý trả lời</summary>

1. SwiftData theo dõi từng object (tham chiếu) để biết object nào vừa đổi và cần ghi lại; `struct` bị sao chép nên không theo dõi được.
2. UI test đóng app ngay sau khi danh sách hiện ra; chờ autosave thì dữ liệu có thể chưa kịp xuống file.
3. App có thể bị tắt giữa lúc đang xoá, hoặc một màn hình cũ ghi thêm một nhịp sau khi đổi máy chủ; có khoá thì bản ghi sót không bao giờ hiện ở máy chủ mới.
4. Khi dữ liệu lớn (hàng chục nghìn bản ghi, nhập file lớn) và đọc ghi trên main thread làm giật giao diện.
5. Dữ liệu chỉ là bản sao, máy chủ giữ bản thật: mất thì tải lại. Dữ liệu người dùng tự nhập thì phải viết migration.

</details>
