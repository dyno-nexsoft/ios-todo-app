# Bài 17: Tìm kiếm, lọc job và chia sẻ log

[← Bài 16](bai-16-swift-charts.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 18 →](bai-18-ipad.md)

Máy chủ có vài chục tới vài trăm job: cuộn bằng mắt để tìm "job test trên nhánh feature/sync" rất chậm, nhất là khi đang mất mạng. Còn khi build lỗi, việc tiếp theo thường là gửi log cho đồng nghiệp: chụp màn hình thì không tìm chữ được, dán đoạn chữ dài thì tin nhắn bị cắt. Bài này giải quyết cả hai: tìm và lọc ngay trên máy, chia sẻ log thành file.

Tab **Job** có ô tìm kiếm ngay dưới tiêu đề: gõ `sync`, `107` hay `chay test` là danh sách lọc lại ngay, không phải chờ máy chủ, kể cả khi mất mạng (đang xem bản đã lưu của [Bài 15](bai-15-swiftdata-offline.md)). Nút lọc ở góc phải chọn trạng thái (đang chạy, lỗi, thành công…) và kết hợp được với ô tìm kiếm.

Màn **Log** có thêm hai nút: **Sao chép log** (dán vào Ghi chú, Slack…) và **Chia sẻ log**, gửi log thành một file `log-job-107.txt` qua AirDrop, tin nhắn, Mail hay **Lưu vào Tệp**. Menu **Thao tác** của chi tiết job có **Chia sẻ link job**: link `ciapp://job/j-demo-107` mở thẳng job đó trên iPhone có app.

| Tìm kiếm | Chia sẻ log |
| :---: | :---: |
| <img src="screenshots/28-tim-kiem.png" width="240"> | <img src="screenshots/29-chia-se-log.png" width="240"> |

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Hàm lọc thuần | `Packages/CIKit/Sources/CIFeatures/Jobs/JobSearch.swift` | Chuẩn hoá chữ (bỏ dấu, chữ thường), tách từ, lọc theo chữ VÀ trạng thái. Không import SwiftUI |
| ViewModel | `Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift` | `searchText`, `visibleJobs` (danh sách đã tải sau khi lọc), bộ lọc trạng thái lọc ngay trên máy rồi hỏi lại máy chủ |
| Danh sách | `CIApp/Features/Jobs/JobsView.swift` | `.searchable`, `ContentUnavailableView.search` khi không có kết quả |
| File log (thuần) | `Packages/CIKit/Sources/CIFeatures/JobDetail/LogExport.swift` | Tên file theo số job, nội dung file. Không import SwiftUI |
| File log (`Transferable`) | `CIApp/Features/JobDetail/LogExport+Transferable.swift` | Cho `ShareLink` biết gửi gì: byte văn bản UTF-8 kèm tên file |
| Màn log | `CIApp/Features/JobDetail/LogView.swift` | Nút **Sao chép log** (`UIPasteboard`) và **Chia sẻ log** (`ShareLink`) |
| Link job | `CIApp/Features/JobDetail/JobDetailView.swift`, `CIApp/Features/Jobs/JobComponents.swift` (`JobContextMenu`) | `ShareLink(item: DeepLink.job(id:).url)` trong menu **Thao tác** của màn chi tiết, và trong menu nhấn giữ một dòng job ở danh sách (kèm **Sao chép link job**) |

## Ô tìm kiếm: `.searchable`

```swift
List { ForEach(model.visibleJobs) { job in ... } }
    .searchable(text: $model.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text("Tên job, số job, nhánh"))
```

`.searchable` đặt ô tìm kiếm của iOS vào thanh điều hướng và nối chữ gõ vào `searchText`. App tự lọc: SwiftUI chỉ lo phần giao diện (ô nhập, nút Huỷ, bàn phím).

- **`placement: .navigationBarDrawer(displayMode: .always)`**: ô tìm kiếm luôn nằm ngay dưới tiêu đề "Job", không ẩn đi khi cuộn. Mặc định (`.automatic`) thì tuỳ bản iOS: có bản ẩn ô khi cuộn xuống, iOS 26 trên iPhone còn có thể đưa ô xuống cuối màn hình. Ghi rõ chỗ đặt thì giao diện và UI test giống nhau trên mọi bản iOS.
- **`prompt`**: chữ mờ gợi ý trong ô, cho biết tìm được theo gì. Được dịch như mọi chuỗi khác (`Localizable.xcstrings`).
- `searchText` nằm trong ViewModel, không phải `@State` của View: logic lọc test được bằng `swift test` mà không cần giao diện.

### Tìm theo gì

`JobSearch.searchableText(of:displayName:)` gom các trường sau thành một đoạn chữ, rồi kiểm tra mỗi từ đã gõ có nằm trong đó không:

| Trường | Ví dụ | Gõ được |
| --- | --- | --- |
| Mã job | `j-demo-107` | `107`, `j-demo-107` |
| Số lần chạy | `#107` | `#107`, `107` |
| Tên action | `xcode.test` | `test`, `xcode.test` |
| Tên dễ đọc đang hiện | `Chạy test` | `chạy test`, `chay test`, `CHAY` |
| Nhánh / commit (tham số `branch`, `commit`, `ref`, `sha`, `tag`) | `feature/sync` | `sync`, `feature/sync` |

Gõ nhiều từ thì job phải có **đủ** các từ, ở trường nào cũng được: `test feature` ra các job test chạy trên nhánh `feature/…`. Người tạo job và dòng log cuối không được tìm, để kết quả không bị "lẫn" vì một chữ tình cờ trong log.

Tên dễ đọc ("Chạy test", "Build ứng dụng") là `LocalizedStringResource`, chỉ có trên nền tảng Apple. Vì vậy `JobSearch` không tự tính tên này mà nhận một closure `displayName` từ View:

```swift
JobsViewModel(api: api, ..., displayName: { job in job.displayName.map { String(localized: $0) } })
```

App đang chạy tiếng Anh thì tên là "Run tests", và tìm theo đúng chữ người dùng đang thấy.

### Không phân biệt hoa thường và dấu tiếng Việt

```swift
static func normalize(_ text: String) -> String {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .replacingOccurrences(of: "đ", with: "d")
        .replacingOccurrences(of: "Đ", with: "d")
}
```

- `.caseInsensitive`: `TEST` → `test`.
- `.diacriticInsensitive`: bỏ dấu ghép được: `ạ` → `a`, `ổ` → `o`, `ư` → `u`. Trong Unicode, `ạ` có thể viết thành `a` + dấu nặng, nên Foundation tách được.
- **`đ` phải tự đổi**: `đ` (U+0111) là một chữ riêng, không phải `d` + dấu, nên `.diacriticInsensitive` giữ nguyên. Không đổi thì gõ `dong goi` không ra "Đóng gói".
- `locale: nil`: cách so sánh không đổi theo ngôn ngữ của máy (ví dụ tiếng Thổ Nhĩ Kỳ có quy tắc riêng cho chữ `I`).

`folding(options:locale:)` có cả trên Windows/Linux (Foundation mã nguồn mở), nên unit test có dấu và không dấu chạy được bằng `swift test`.

### Không có kết quả: `ContentUnavailableView.search`

```swift
if model.isSearching, model.visibleJobs.isEmpty {
    ContentUnavailableView.search(text: query)
}
```

`ContentUnavailableView` (iOS 17) là màn "trống" chuẩn của Apple: icon, tiêu đề, mô tả. Bản `.search(text:)` hiện icon kính lúp, câu báo không có kết quả cho chữ đã gõ và gợi ý thử từ khác (tiếng Anh: "No Results for “qqq”"). Chữ do Apple dịch sẵn theo ngôn ngữ của máy, app không cần thêm bản dịch. Đã tải được job nhưng không job nào đúng trạng thái đang chọn (không gõ chữ) thì vẫn hiện màn "Không có job nào" cũ.

## Bộ lọc trạng thái: Menu trên thanh điều hướng

SwiftUI có hai cách đặt bộ lọc cạnh ô tìm kiếm:

| | `searchScopes` (iOS 16.4+) | Menu/Picker trên thanh điều hướng |
| --- | --- | --- |
| Ở đâu | Thanh nút ngay dưới ô tìm kiếm | Nút ở góc phải tiêu đề |
| Khi nào thấy | Chỉ khi đang tìm (`activation: .onSearchPresentation` hoặc `.onTextEntry`) | Luôn luôn, cả khi không tìm |
| Số lựa chọn | Vài lựa chọn ngắn (thanh chia đoạn) | Bao nhiêu cũng được, có icon |

App chọn **Menu trên thanh điều hướng**, vì:

1. **Đã có sẵn**: tab Job có nút lọc theo trạng thái từ những bài đầu (`filterMenu`). Thêm `searchScopes` nữa là hai bộ lọc trạng thái trên cùng một màn hình, người dùng không biết cái nào đang có tác dụng.
2. **Lọc cả khi không tìm**: "chỉ xem job lỗi" là việc hay làm mà không cần gõ gì. Scope chỉ hiện khi ô tìm kiếm đang mở.
3. **Đủ sáu trạng thái**: đang chạy, đang chờ, lỗi, thành công, đã huỷ, tất cả. Sáu đoạn trên thanh scope của iPhone bị bóp chữ.
4. **iOS 26 có lỗi với thanh scope**: trên diễn đàn Apple Developer có báo cáo nút scope không hiện khi ô tìm kiếm nằm trong thanh điều hướng, và thanh scope ẩn còn "nuốt" lần chạm vào dòng đầu danh sách (FB19771313, FB17888632, còn gặp ở các bản 26.1–26.2 beta). CI chạy Simulator iOS 26, nên UI test dựa vào thanh scope dễ đỏ vì lỗi của hệ thống, không phải của app.

Đổi lại, khi ô tìm kiếm đang nhập, iPhone thường thu thanh tiêu đề lên và ẩn các nút của nó, kể cả nút lọc: chọn trạng thái trước rồi mới gõ (hoặc bấm **Huỷ**, đổi bộ lọc, gõ lại). UI test cũng làm theo thứ tự này.

### Lọc ngay trên máy, rồi hỏi lại máy chủ

Trước bài này, đổi bộ lọc là xoá danh sách và chờ máy chủ trả danh sách đã lọc. Mất mạng thì danh sách trống. Giờ đổi bộ lọc làm hai việc:

1. **Lọc ngay trên danh sách đã tải** (`visibleJobs`): thấy kết quả tức thì. Mất mạng thì lọc trên bản đã lưu.
2. **Hỏi lại máy chủ** danh sách đúng trạng thái đó (`GET /jobs?state=failed`): thấy cả job lỗi cũ chưa tải tới. Có kết quả thì thay vào; lỗi mạng thì giữ danh sách đang hiện.

ViewModel nhớ danh sách đang có là do máy chủ lọc theo trạng thái nào (`loadedFilter`). Danh sách đầy đủ ("Tất cả" hoặc bản đã lưu) thì giữ lại khi đổi bộ lọc. Danh sách máy chủ đã lọc (ví dụ chỉ có job lỗi) thì bỏ khi đổi sang bộ lọc khác, vì lọc tiếp trên đó không ra đủ job. Danh sách đã lọc cũng không được lưu xuống máy: bản lưu offline luôn là danh sách "Tất cả".

Ô tìm kiếm thì **chỉ** lọc trên máy, không gửi chữ lên máy chủ (API không có tham số tìm kiếm). Nghĩa là chỉ tìm được trong các job đã tải: cuộn xuống để tải thêm trang thì tìm được job cũ hơn.

## Chia sẻ log thành file: `ShareLink` và `Transferable`

```swift
ShareLink(item: export,
          preview: SharePreview(export.fileName, image: Image(systemName: "doc.text"))) {
    Label("Chia sẻ log", systemImage: "square.and.arrow.up")
}
```

`ShareLink` (iOS 16) là nút mở **bảng chia sẻ** của iOS. Trước bài này nút chia sẻ gửi log dưới dạng một đoạn chữ dài: tin nhắn bị cắt, bên nhận không lưu thành file được. Giờ nó gửi một **file** `.txt`.

`item` là bất kỳ giá trị nào **`Transferable`**: protocol của Apple mô tả "giá trị này chuyển sang app khác dưới dạng gì":

```swift
extension LogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .utf8PlainText) { export in
            export.data
        }
        .suggestedFileName { export in
            export.fileName      // "log-job-107.txt"
        }
    }
}
```

- **`DataRepresentation`**: đưa cả nội dung dạng `Data`, kèm kiểu nội dung (`UTType`). `.utf8PlainText` là file văn bản UTF-8 (đuôi `.txt`), để chữ tiếng Việt và emoji trong log hiện đúng ở app nhận.
- **`.suggestedFileName { ... }`**: bản nhận closure (iOS 17+) cho mỗi log một tên riêng theo số job. Bản iOS 16 chỉ nhận một chuỗi cố định, mọi log sẽ trùng tên.
- **`FileRepresentation`** là cách còn lại: ghi nội dung ra file tạm rồi đưa đường dẫn. Hợp với file lớn không muốn đọc hết vào RAM. Log trong app đã giới hạn 20.000 dòng (`LogBuffer.maxLines`) nên `DataRepresentation` đủ dùng, và không phải dọn file tạm. Trên diễn đàn Apple còn có báo cáo "Lưu vào Tệp" không chạy với `FileRepresentation` trên iOS 17.
- **`preview`**: `ShareLink` chỉ bỏ qua được phần xem trước khi chia sẻ URL hoặc chuỗi. Với kiểu `Transferable` tự viết phải đưa `SharePreview` (tiêu đề và hình hiện ở đầu bảng chia sẻ).

Phần thuần (tên file, nội dung) nằm ở `LogExport.swift`, test được trên Windows. Phần `Transferable` nằm riêng ở `LogExport+Transferable.swift` vì CoreTransferable chỉ có trên nền tảng Apple, cùng cách tách như `JobState+Title.swift`.

**Nội dung file** là log đang hiện trên màn hình (đã bỏ mã màu ANSI), kết thúc bằng một dấu xuống dòng. Không thêm địa chỉ máy chủ, API key hay tên người dùng. Log là output của script CI trên máy chủ: script in ra bí mật (token…) thì bí mật đó nằm trong log, hãy che nó ở phía máy chủ.

### Sao chép log

```swift
UIPasteboard.general.string = export.content
```

Nhanh hơn mở bảng chia sẻ khi chỉ muốn dán log vào đâu đó. Bấm xong, nút đổi thành **Đã sao chép** (icon dấu tích) trong 2 giây, nhờ `.task(id: copied)`: đổi `copied` thì SwiftUI huỷ lần chờ cũ và chạy lần chờ mới. Ghi vào bộ nhớ tạm không cần xin quyền; chỉ **đọc** từ bộ nhớ tạm mới làm iOS hỏi "Cho phép dán?".

## Chia sẻ link job

```swift
ShareLink(item: DeepLink.job(id: job.id).url) {
    Label("Chia sẻ link job", systemImage: "square.and.arrow.up")
}
```

Dùng lại `DeepLink` của [Bài 9](bai-09-thong-bao-va-deep-link.md): link `ciapp://job/j-demo-107` chỉ chứa **mã job**. Không có địa chỉ máy chủ, không có API key, nên gửi nhầm cũng không lộ gì. Người nhận chạm vào link thì app của họ mở đúng job đó, nếu app đang kết nối **cùng máy chủ**. Chia sẻ URL thì `ShareLink` không cần `preview`.

`ShareLink` đặt được trong `Menu`: nó thành một mục của menu, chạm vào thì menu đóng và bảng chia sẻ mở.

Không cần mở màn chi tiết mới chia sẻ được: **nhấn giữ** một dòng job (tab Job, tab Máy chủ) thì hiện menu
`JobContextMenu`, giống nhấn giữ một thư trong Mail. Menu có hai mục, cùng một link `ciapp://job/<mã>`:

```swift
.contextMenu { JobContextMenu(job: job) }

// JobContextMenu
ShareLink(item: url) { Label("Chia sẻ link job", systemImage: "square.and.arrow.up") }
Button("Sao chép link job", systemImage: "link") { UIPasteboard.general.url = url }
```

Hai menu dùng cùng chữ và cùng icon cho "Chia sẻ link job", để người dùng nhận ra đó là một việc ([Bài 33](bai-33-trai-nghiem-kieu-apple.md)).

## Test

| Test | Ở đâu | Kiểm tra gì |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/JobSearchTests.swift` | Windows và CI | Chuẩn hoá chữ (có dấu, không dấu, `đ`), chuỗi rỗng, số job, nhánh, nhiều từ, kết hợp trạng thái; ViewModel lọc ngay, lọc khi mất mạng; tên và nội dung file log |
| `Packages/CIKit/Tests/CIFeaturesTests/OfflineCacheTests.swift` | Windows và CI | Danh sách đã lọc không được lưu; mất mạng thì bộ lọc chạy trên bản đã lưu |
| `CIAppTests/LocalizationTests.swift` | Chỉ CI macOS | Bản dịch "Tên job, số job, nhánh", "Chia sẻ link job" |
| `CIAppUITests/SearchAndShareTests.swift` | Chỉ CI macOS | Gõ `sync` thấy job 107 (ảnh `28-tim-kiem`), gõ chuỗi lạ thấy màn không có kết quả; bộ lọc "Lỗi" + tìm "feature"; sao chép và chia sẻ log (ảnh `29-chia-se-log`); menu có "Chia sẻ link job" |

**CI kiểm tra bài này thế nào:** máy `flows` chạy `LocalizationTests` và bốn UI test của `SearchAndShareTests`: `testSearchFindsJobAndShowsNoResults` (chụp `docs/screenshots/28-tim-kiem.png`), `testFilterCombinesWithSearch`, `testCopyAndShareLog` (chụp `29-chia-se-log.png`), `testJobMenuHasShareLink`. Máy `screenshots` chạy `AccessibilityAuditTests` trên màn danh sách có ô tìm kiếm.

### Bảng chia sẻ trong UI test

Bảng chia sẻ (`UIActivityViewController`) không phải view của app: iOS vẽ nó ở một tiến trình khác rồi nhúng vào cửa sổ của app. XCUITest vẫn thấy các phần tử của nó trong cây phần tử của app, nhưng chúng không có `accessibilityIdentifier` do app đặt, và tên nội bộ thay đổi qua các bản iOS. Test tìm bảng theo nhiều dấu hiệu cùng lúc: identifier `ActivityListView` hoặc `UIActivityContentView` (tên Apple dùng ở các bản iOS khác nhau), hoặc nút **Lưu vào Tệp** (luôn có khi chia sẻ một file). Tìm thấy thì bấm nút **Đóng** (hoặc vuốt xuống) và kiểm tra bảng đã đóng.

Nếu iOS đổi cách dựng và không dấu hiệu nào khớp, test **không** đỏ (nút đã bấm được, ảnh 29 vẫn được chụp), mà đính kèm cây phần tử (`cay-phan-tu-khi-chia-se`) vào kết quả test để sửa cách tìm ở lần sau.

### Ảnh chụp và kiểm tra trợ năng

- Ô tìm kiếm luôn hiện dưới tiêu đề nên ảnh **02, 08, 10, 13** (danh sách job) có thêm ô tìm kiếm, danh sách thấp xuống một chút. Ảnh **04, 09** (log) có thêm nút Sao chép trên thanh điều hướng.
- `AccessibilityAuditTests` kiểm tra màn danh sách cùng ô tìm kiếm. Ô tìm kiếm là control của hệ thống (UIKit `UISearchBar`), app không đổi được màu chữ gợi ý hay cỡ chữ của nó, nên được thêm vào danh sách control hệ thống bỏ qua (`.searchField`, cùng nhóm với thanh tab và segmented control). Các nút mới trên thanh điều hướng đã nằm trong quy tắc "control của thanh điều hướng".

## Giới hạn

- Chỉ tìm trong các job đã tải (trang đầu, các trang đã cuộn tới, hoặc bản đã lưu tối đa 100 job). Job cũ hơn phải cuộn tới, hoặc dùng bộ lọc trạng thái (hỏi máy chủ).
- Khi ô tìm kiếm đang nhập, nút lọc có thể bị ẩn (xem trên). Chọn bộ lọc trước khi gõ.
- Link job chỉ mở được trên iPhone đã cài app và kết nối cùng máy chủ. Link không chứa địa chỉ máy chủ là cố ý, để không lộ địa chỉ mạng nội bộ.
- File log là phần log đang có trong app: log rất dài chỉ còn 20.000 dòng cuối. Log đầy đủ nằm trên máy chủ.
- **Trên Windows** chạy được `JobSearch`, `LogExport` và `JobsViewModel` (`swift test`). `.searchable`, `ShareLink`, `Transferable`, `UIPasteboard` chỉ có trên nền tảng Apple, nên chỉ được biên dịch và thử trên CI macOS. Gửi thật qua AirDrop hay mở link `ciapp://` từ tin nhắn thì cần iPhone thật ([Cài lên iPhone](cai-len-iphone.md)); không cần tài khoản Apple trả phí.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [JobSearch.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobSearch.swift): `normalize` (bỏ dấu, tự đổi `đ`), `terms(of:)`, `searchableText(of:displayName:)`, `filter` (chữ VÀ trạng thái).
2. [JobSearchTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/JobSearchTests.swift): test có tham số `@Test(arguments:)` cho nhiều cách gõ cùng một chữ.
3. [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift): `searchText`, `visibleJobs`, `loadedFilter` (lọc trên máy trước, hỏi máy chủ sau).
4. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): `.searchable(placement: .navigationBarDrawer(displayMode: .always))`, `ContentUnavailableView.search`.
5. [LogExport.swift](../Packages/CIKit/Sources/CIFeatures/JobDetail/LogExport.swift) rồi [LogExport+Transferable.swift](../CIApp/Features/JobDetail/LogExport+Transferable.swift): phần thuần (tên file, nội dung) tách khỏi phần `Transferable`.
6. [LogView.swift](../CIApp/Features/JobDetail/LogView.swift): `ShareLink` có `SharePreview`, nút Sao chép với `.task(id: copied)`.

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `JobSearch.normalize`, xoá hai dòng `.replacingOccurrences(of: "đ"…)` và `(of: "Đ"…)`. Chạy `swift test --package-path Packages/CIKit`: `removesCaseAndVietnameseMarks` đỏ ở hai bộ tham số có chữ Đ.
   Gợi ý: `"đ".folding(options: .diacriticInsensitive, locale: nil)` trả về gì, và vì sao?
2. **Đổi VÀ thành HOẶC.** Đổi `terms.allSatisfy { text.contains($0) }` thành `terms.contains { text.contains($0) }`. Test `everyTermMustMatch` đỏ.
   Gợi ý: với HOẶC, gõ `test feature/widgets` sẽ ra những job nào?
3. **Mở rộng.** Cho tìm được theo tham số `pr` (số pull request): thêm `"pr"` vào `referenceParameterKeys`, viết test mới giống `matchesCommitParameter` với `actionParams: ["pr": .string("42")]`.
   Gợi ý: kiểm tra thêm là gõ `42` không làm `doesNotSearchOtherFields` hay `combinesQueryWithState` đổi kết quả.
4. **Xem CI bắt lỗi.** Xoá `"branch"` khỏi `referenceParameterKeys`. Trên Windows `matchesBranch` đỏ. Đẩy nhánh lên: `testSearchFindsJobAndShowsNoResults` trên máy `flows` đỏ (gõ `sync` không còn ra job 107), ảnh `28-tim-kiem` không được chụp.
   Gợi ý: job 107 của máy chủ demo chỉ có chữ "sync" trong tham số `branch` (xem `DemoCIServer.swift`).

**Tự kiểm tra:**

1. Vì sao `searchText` nằm trong ViewModel mà không phải `@State` của View?
2. Vì sao `JobSearch` nhận closure `displayName` thay vì tự tính tên dễ đọc của job?
3. Bộ lọc trạng thái làm hai việc khi đổi; còn ô tìm kiếm thì không bao giờ gửi chữ lên máy chủ. Vì sao?
4. `DataRepresentation` và `FileRepresentation` khác nhau thế nào, vì sao app chọn cái đầu?
5. Link `ciapp://job/<id>` không chứa địa chỉ máy chủ: lợi gì, thiệt gì?

<details>
<summary>Gợi ý trả lời</summary>

1. Để logic lọc test được bằng `swift test` trên Windows, không cần giao diện.
2. Tên dễ đọc là `LocalizedStringResource`, chỉ có trên nền tảng Apple; nhận closure thì `JobSearch` vẫn thuần Foundation, và tìm theo đúng chữ người dùng đang thấy (kể cả khi app chạy tiếng Anh).
3. Lọc ngay trên máy để thấy kết quả tức thì (kể cả khi mất mạng), rồi hỏi máy chủ để có cả job cũ chưa tải. Ô tìm kiếm chỉ lọc trên máy vì API không có tham số tìm kiếm.
4. `DataRepresentation` đưa cả nội dung dạng `Data`; `FileRepresentation` ghi ra file tạm rồi đưa đường dẫn. Log đã giới hạn 20.000 dòng nên `Data` đủ, không phải dọn file tạm, và tránh lỗi "Lưu vào Tệp" đã được báo với `FileRepresentation`.
5. Lợi: gửi nhầm cũng không lộ địa chỉ mạng nội bộ hay API key. Thiệt: chỉ mở được trên máy đã cài app và đang kết nối cùng máy chủ.

</details>
