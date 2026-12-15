# Bài 11: Widget và App Intents

[← Bài 10](bai-10-khoa-app-face-id.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 12 →](bai-12-quet-qr.md)

Xem nhanh tình hình CI ngay trên màn hình chính, không cần mở app. Hỏi Siri hoặc bấm một phím tắt để mở job lỗi gần nhất.

Bài 27 thêm nút "Đã xem" vào widget và nút mở app trong Trung tâm điều khiển: xem [Widget tương tác và Trung tâm điều khiển](bai-27-widget-tuong-tac.md).

| Widget nhỏ | Widget vừa |
| :---: | :---: |
| <img src="screenshots/19-widget-nho.png" width="180"> | <img src="screenshots/20-widget-vua.png" width="360"> |

## Widget là một chương trình riêng

Widget không chạy bên trong app. Nó là một **app extension** (`CIAppWidget/`), được build thành `CIAppWidget.appex` và nhúng vào `CIApp.app/PlugIns/`. iOS chạy extension khi cần vẽ widget, lưu lại hình, rồi tắt extension đi. Vì vậy widget không tự cập nhật liên tục như một màn hình trong app.

Trong `project.yml`:

| Khoá | Ý nghĩa |
| --- | --- |
| `type: app-extension` | target loại extension |
| `dependencies: - target: CIAppWidget` (trong target app) | build extension trước, rồi nhúng vào app (XcodeGen mặc định nhúng khi target là application) |
| `PRODUCT_BUNDLE_IDENTIFIER: $(APP_BUNDLE_ID).widget` | phải bắt đầu bằng Bundle ID của app, nếu không iOS từ chối cài (`APP_BUNDLE_ID`: xem [Kiến trúc](kien-truc.md#bundle-id-và-các-tên-định-danh)) |
| `INFOPLIST_FILE: Config/CIAppWidget-Info.plist` | chứa `NSExtension → NSExtensionPointIdentifier: com.apple.widgetkit-extension`: báo iOS đây là widget |
| `CODE_SIGN_ENTITLEMENTS` | App Group, xem phần sau |

Info.plist và file entitlements viết tay trong `Config/`, không dùng khoá `info:` hay `entitlements:` của XcodeGen. Hai khoá đó sinh file lúc chạy `xcodegen`, mà job test trên CI chỉ dùng file đã commit, không chạy `xcodegen`.

### Các mảnh ghép

| File | Thuộc | Làm gì |
| --- | --- | --- |
| `Packages/CIKit/Sources/CIModels/JobSummary.swift` | app + widget | Bản tóm tắt: số job đang chạy, đang chờ, job lỗi gần nhất. Mã hoá JSON, chọn deep link |
| `Packages/CIKit/Sources/CIModels/JobSummaryStore.swift` | app + widget | Đọc, ghi bản tóm tắt trong UserDefaults của App Group |
| `Packages/CIKit/Sources/CIWidgetUI/JobSummaryWidgetView.swift` | app + widget | Giao diện widget (chỉ SwiftUI) |
| `Packages/CIKit/Sources/CIFeatures/Widget/JobSummaryPublishing.swift` | app | Làm bản tóm tắt từ trang job vừa tải |
| `CIApp/Widget/WidgetSummaryPublisher.swift` | app | Ghi vào App Group, gọi `WidgetCenter.shared.reloadAllTimelines()` |
| `CIAppWidget/JobSummaryWidget.swift` | widget | `TimelineProvider`, nền widget, `widgetURL` |
| `CIAppWidget/CIAppWidgetBundle.swift` | widget | `@main`: gom widget này với Live Activity của [Bài 14](bai-14-live-activities.md) và control của [Bài 27](bai-27-widget-tuong-tac.md) |

Extension không `import CIApp` được (hai chương trình riêng). Những gì hai bên cùng cần nằm trong module của package `CIKit` mà cả hai cùng phụ thuộc (Bài 21, xem [Chia module](bai-21-chia-module.md)): bản tóm tắt job và kho App Group ở `CIModels`, giao diện widget ở `CIWidgetUI`, deep link ở `CIShared` (UI test cũng dùng module này). Trước Bài 21, các file này nằm trong `CIApp/WidgetShared/` và được biên dịch vào cả hai target.

## Dữ liệu: App Group, không gọi mạng

Widget **không tự gọi máy chủ**. API key nằm trong Keychain của app, mà muốn extension đọc chung Keychain thì phải ký app bằng tài khoản Apple Developer. Thay vào đó:

1. Mỗi lần tải danh sách job (lần đầu, kéo làm mới, tự làm mới mỗi 5 giây), `JobsViewModel` làm bản tóm tắt từ trang đầu (30 job mới nhất). Đang lọc theo trạng thái thì bỏ qua, vì trang đó không phải toàn cảnh.
2. `WidgetSummaryPublisher` ghi bản tóm tắt (JSON) vào **UserDefaults của App Group** `group.io.github.dynonexsoft.ciapp`.
3. Rồi gọi `WidgetCenter.shared.reloadAllTimelines()`: iOS hỏi lại widget và vẽ hình mới.

Số liệu không đổi thì không ghi và không bảo widget vẽ lại. iOS giới hạn số lần widget được vẽ lại, còn app thì tải lại mỗi 5 giây. Ngoại lệ: quá 15 phút chưa ghi thì vẫn ghi lại, để dòng "Cập nhật 14:05" (giờ ghi lần cuối) trên widget không quá cũ.

**App Group** là một vùng dữ liệu chung. Mọi target khai báo cùng tên App Group trong entitlements (`Config/CIApp.entitlements`, `Config/CIAppWidget.entitlements`) thì đọc ghi chung được. `UserDefaults.standard` thì không: mỗi chương trình có "hộp cát" (sandbox) riêng.

### Cài bằng Sideloadly với Apple ID miễn phí

App Group cần được Apple cấp cho đúng tài khoản ký app. Ký bằng Apple ID miễn phí qua Sideloadly thì **có thể không được cấp**. Khi đó app và widget mỗi bên đọc ghi kho riêng của mình: app vẫn chạy bình thường, còn widget không thấy dữ liệu và hiện **"Chưa có dữ liệu"** thay vì báo lỗi hay để trống.

Extension cũng tính là một App ID. Apple ID miễn phí chỉ được tạo một số App ID mới mỗi tuần, nên cài app có widget tốn thêm một App ID.

## Timeline và Swift 6

```swift
struct JobSummaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> JobSummaryEntry
    func getSnapshot(in context: Context, completion: @escaping @Sendable (JobSummaryEntry) -> Void)
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<JobSummaryEntry>) -> Void)
}
```

- `placeholder`: hình mẫu khi chưa có dữ liệu (hiện mờ).
- `getSnapshot`: hình trong bộ chọn widget. Chưa có dữ liệu thật thì dùng dữ liệu mẫu cho dễ hình dung.
- `getTimeline`: các khung hình sẽ hiện. Ở đây chỉ một khung, `policy: .never` (không tự hỏi lại), vì app báo mỗi khi dữ liệu đổi.

Trong SDK mới, các hàm `completion` có `@Sendable`, nên chữ ký ở trên phải ghi đúng như vậy. Mọi việc ở đây chạy đồng bộ (đọc UserDefaults) rồi gọi `completion` ngay, không có `Task` hay dữ liệu dùng chung giữa các luồng. `JobSummary` là struct `Sendable`.

Chạm vào widget: `.widgetURL(...)` mở app bằng deep link của [Bài 9](bai-09-thong-bao-va-deep-link.md). Có job lỗi thì `ciapp://job/<id>`, không thì `ciapp://jobs`.

Từ iOS 17 widget phải khai báo nền bằng `.containerBackground(_:for: .widget)`. iOS tự bỏ nền ở màn hình khoá và chế độ StandBy.

## App Intents: Siri và Phím tắt

`CIApp/Intents/CIAppIntents.swift`:

| Intent | Làm gì |
| --- | --- |
| `OpenLatestFailedJobIntent` "Mở job lỗi gần nhất" | `openAppWhenRun = true`: đưa app lên rồi mở chi tiết job lỗi gần nhất (không có thì mở tab Job) |
| `RunningJobsIntent` "Xem số job đang chạy" | Trả lời một câu ("Có 1 job đang chạy và 1 job đang chờ.") để Siri đọc, Phím tắt hiện ra. Không mở app |
| `CIAppShortcuts` (`AppShortcutsProvider`) | Câu lệnh có sẵn ngay khi cài app, không phải tự tạo phím tắt |

Xcode đọc các struct intent lúc build (bước *Extract App Intents metadata*), nên chúng có trong app Phím tắt ngay sau khi cài.

Dữ liệu: chế độ demo thì intent hỏi thẳng `DemoCIServer`, không thì đọc bản tóm tắt trong App Group. Intent không gọi máy chủ thật, giống widget.

Mở màn hình từ intent: intent không phải View nên không có `AppRouter` trong Environment. Cửa sổ đang dùng đăng ký hàm mở link vào `IntentNavigator` (`Packages/CIKit/Sources/CIFeatures/Intents/IntentLogic.swift`; từ Bài 30 mỗi cửa sổ có router riêng, xem `CIApp/App/SceneRoot.swift`); intent gọi `IntentNavigator.open(link)`. Nếu intent chạy trước khi app đăng ký xong, link được giữ lại và mở ngay sau đó.

Swift 6:

- `AppIntent` kế thừa `Sendable`: struct intent không giữ trạng thái thay đổi được.
- `perform()` gắn `@MainActor` vì đọc `ServerStore` và mở màn hình qua router. Hàm `async` thì được phép: nơi gọi luôn `await`.
- `title`, `description`, `openAppWhenRun` viết dạng computed (`static var title: LocalizedStringResource { "…" }`) như ví dụ trong tài liệu của Apple. Không có biến `static` lưu trữ nào để Swift 6 phải kiểm tra an toàn đa luồng.
- Từ iOS 26 Apple khuyên dùng `supportedModes` thay cho `openAppWhenRun`. App vẫn hỗ trợ iOS 17 nên giữ `openAppWhenRun`.

### Câu lệnh tiếng Việt và tiếng Anh

Mỗi câu phải chứa tên app (`\(.applicationName)`) đúng một lần; Xcode kiểm tra điều này lúc build. Siri chưa hỗ trợ tiếng Việt, nên mỗi intent có hai câu:

- "Mở job lỗi gần nhất trong CI" / "Open the latest failed job in CI"
- "Có bao nhiêu job đang chạy trong CI" / "How many jobs are running in CI"

Cách chuẩn để dịch câu lệnh là một String Catalog riêng tên `AppShortcuts.xcstrings`. Không có Mac để kiểm tra định dạng khoá của catalog đó, nên bài này ghi thẳng cả hai ngôn ngữ trong code. Tên intent (`title`, `shortTitle`) thì vẫn dịch qua `Localizable.xcstrings` như mọi chuỗi khác.

## Đa ngôn ngữ của widget

Extension có bundle riêng, nên chữ trên widget được tra trong bản dịch của chính extension. Target widget biên dịch chung file `CIApp/Resources/Localizable.xcstrings` với app (xem `sources` trong `project.yml`), nên chỉ có một catalog, thêm chuỗi một lần. `AppShellTests` kiểm tra extension có `en.lproj`.

## Thử trên CI

- **Unit test, chạy cả trên Windows**:
  - `Packages/CIKit/Tests/CIFeaturesTests/JobSummaryTests.swift`: làm bản tóm tắt từ job mẫu (`summarizesDemoJobs`), chọn deep link (`linkOpensLatestFailedJob`), mã hoá và giải mã, cả dữ liệu hỏng (`invalidDataDecodesToNil`), khi nào ghi lại (`replacesOnlyWhenContentChangesOrIsOld`), kho UserDefaults (`JobSummaryStoreTests`).
  - `Packages/CIKit/Tests/CIFeaturesTests/WidgetTests.swift`: `JobsViewModel` gửi bản tóm tắt (`publishesSummaryAfterLoading`, `doesNotPublishWhileFiltered`), `IntentNavigatorTests`, câu trả lời của intent (`JobSummaryAnswerTests`).
- **Extension đã được nhúng** (`AppShellTests.swift`, macOS): tìm `CIAppWidget.appex` trong app, kiểm tra Bundle ID, `NSExtensionPointIdentifier`, bản dịch tiếng Anh, phiên bản trùng với app.
- **Ảnh widget** (`CIAppTests/WidgetSnapshotTests.swift`): UI test khó thêm widget lên màn hình chính của Simulator, nên test vẽ thẳng `JobSummaryWidgetView` bằng `ImageRenderer` (cùng file view mà widget dùng). Nền trắng bo góc và lề 16 điểm làm lại gần giống widget thật. Ảnh ghi vào `SCREENSHOT_DIR`, giống `snapshot()` của UI test: `19-widget-nho.png` (`rendersSmallWidget`), `20-widget-vua.png` (`rendersMediumWidget`). Các test `…WithSeenButton` vẽ ảnh 37, 38 của Bài 27.

Trên iPhone: giữ tay trên màn hình chính, bấm **+**, tìm **CI**. Mở app một lần (kể cả chế độ dữ liệu mẫu) để widget có dữ liệu.

## Giới hạn

| Việc | Windows | CI (Simulator) | Cần thêm |
| --- | :---: | :---: | --- |
| Bản tóm tắt, chọn deep link, `IntentNavigator`, câu trả lời intent | `swift test` | có | |
| Hình widget | | vẽ bằng `ImageRenderer`, ảnh 19, 20 | |
| Widget thật trên màn hình chính, bộ chọn widget | | | iPhone thật hoặc Simulator trên Mac |
| Siri, app Phím tắt chạy intent | | chỉ build (bước trích metadata) | iPhone thật hoặc Mac |
| App Group dùng chung giữa app và widget | | | có thể không được cấp với Apple ID miễn phí (widget hiện "Chưa có dữ liệu"); chắc chắn nhất là tài khoản Apple Developer trả phí |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [JobSummary.swift](../Packages/CIKit/Sources/CIModels/JobSummary.swift): dữ liệu widget cần, `shouldReplace` (khi nào ghi lại), `link(for:)`.
2. [JobSummaryPublishing.swift](../Packages/CIKit/Sources/CIFeatures/Widget/JobSummaryPublishing.swift): `init(jobs:now:)` làm bản tóm tắt từ một trang job.
3. [JobSummaryStore.swift](../Packages/CIKit/Sources/CIModels/JobSummaryStore.swift) và [WidgetSummaryPublisher.swift](../CIApp/Widget/WidgetSummaryPublisher.swift): ghi vào App Group rồi `reloadAllTimelines()`.
4. [JobSummaryWidget.swift](../CIAppWidget/JobSummaryWidget.swift): `TimelineProvider` với `completion` `@Sendable`, `policy: .never`, `widgetURL`.
5. [JobSummaryWidgetView.swift](../Packages/CIKit/Sources/CIWidgetUI/JobSummaryWidgetView.swift): giao diện nhỏ, vừa, trạng thái "Chưa có dữ liệu".
6. [CIAppIntents.swift](../CIApp/Intents/CIAppIntents.swift) và [IntentLogic.swift](../Packages/CIKit/Sources/CIFeatures/Intents/IntentLogic.swift): `perform()` gắn `@MainActor`, `IntentNavigator` giữ link chờ.

**Bài tập:**

1. Phá "lỗi gần nhất": trong `JobSummary.init(jobs:now:)` (file `JobSummaryPublishing.swift`), đổi `jobs.first { $0.state == .failed }` thành `jobs.last { … }`. Chạy `swift test --package-path Packages/CIKit --filter JobSummaryTests`.
   Gợi ý: `summarizesDemoJobs` đỏ: máy chủ trả job mới nhất trước, nên `last` là job lỗi cũ nhất trong 48 job mẫu: #62 (trong 40 job cũ thêm cho Bài 16, job test số 98, 92, …, 62 bị lỗi), không phải #107.
2. Phá chống ghi thừa: trong `JobSummary.swift`, đổi `refreshInterval` từ `15 * 60` thành `5`. Chạy lại `JobSummaryTests`.
   Gợi ý: `replacesOnlyWhenContentChangesOrIsOld` đỏ. Nghĩ xem điều gì xảy ra với giới hạn số lần vẽ lại của iOS khi app tải lại mỗi 5 giây.
3. Phá intent chạy sớm: trong `IntentNavigator.open(_:)`, bỏ nhánh `else { pending = link }`. Chạy `swift test --package-path Packages/CIKit --filter IntentNavigatorTests`.
   Gợi ý: `keepsLinkUntilHandlerIsSet` đỏ. Trường hợp thật: Siri mở app đang tắt, intent chạy trước khi cửa sổ kịp đăng ký router.
4. Mở rộng giao diện widget: trong `JobSummaryWidgetView.swift`, đổi màu hoặc thứ tự hai bộ đếm trong `counters(_:)`. Push nhánh, so ảnh `19-widget-nho` và `20-widget-vua` trong PR với `docs/screenshots/`.
   Gợi ý: ảnh do `WidgetSnapshotTests` vẽ thẳng view, không cần thêm widget lên màn hình chính. Đổi chữ hiển thị thì phải thêm bản dịch vào `CIApp/Resources/Localizable.xcstrings` và chạy `python ci/check-translations.py`.

**Tự kiểm tra:**

1. Vì sao widget không tự gọi máy chủ mà đọc bản tóm tắt app ghi sẵn?
2. App Group giải quyết vấn đề gì mà `UserDefaults.standard` không làm được?
3. Vì sao `getTimeline` dùng `policy: .never`? Ai báo widget vẽ lại?
4. Vì sao code dùng chung giữa app và widget phải nằm trong package `CIKit` chứ không trong `CIApp/`?
5. Intent không phải View, vậy nó mở màn hình chi tiết job bằng cách nào?
