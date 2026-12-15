# Bài 27: Widget tương tác và nút trong Trung tâm điều khiển

[← Bài 26](bai-26-swift-concurrency.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 28 →](bai-28-ban-dia-hoa.md)

Widget của [Bài 11](bai-11-widget-va-app-intents.md) chỉ để xem: chạm vào đâu cũng mở app. Từ iOS 17 widget có thể có
**nút** chạy một App Intent ngay trên màn hình chính, không mở app. Từ iOS 18 app còn có thể đặt **control**
(nút hoặc công tắc) vào Trung tâm điều khiển, màn hình khoá và nút Tác vụ.

Bài này thêm hai thứ:

| | Chạy ở đâu | Làm gì |
| --- | --- | --- |
| Nút **"Đã xem"** trên widget (iOS 17) | tiến trình của widget extension | Đánh dấu job lỗi gần nhất là đã xem: widget thôi hiện đỏ cho tới khi có job lỗi mới |
| Control **"Job CI"** (iOS 18) | tiến trình của app (app được mở lên) | Mở app ở tab Job |

| Widget nhỏ có nút | Widget vừa có nút |
| :---: | :---: |
| <img src="screenshots/37-widget-nut-nho.png" width="180"> | <img src="screenshots/38-widget-nut-vua.png" width="360"> |

## Chọn hành động nào cho nút

Widget **không gọi máy chủ** (Bài 11): API key nằm trong Keychain của app, widget không đọc được. Vì vậy những
nút "nghe hay" như **Làm mới** hay **Chạy lại job lỗi** không làm được ở widget:

- *Làm mới*: widget chỉ đọc lại được bản tóm tắt app đã ghi vào App Group. App đã gọi
  `WidgetCenter.shared.reloadAllTimelines()` mỗi lần bản tóm tắt đổi, nên nút này không đem lại số liệu mới nào.
- *Chạy lại job*: cần gọi API bằng API key. Máy chủ giả lập `DemoCIServer` thì sống trong bộ nhớ của app; widget
  là một chương trình khác, tạo `DemoCIServer` riêng sẽ chỉ thấy dữ liệu của chính nó.

Còn lại những việc **chỉ cần dữ liệu dùng chung** trong App Group. "Đã xem" là việc như vậy: ghi một id job vào
App Group là đủ, không cần mạng, không cần app.

Ở Trung tâm điều khiển, hành động hợp lý nhất là **mở app ở tab Job**. Một công tắc "Báo khi job xong" (đọc
cùng khoá với Cài đặt) nghe hợp hơn, nhưng chưa làm ở bài này, vì:

- Khoá `notifications.jobFinished` nằm trong `UserDefaults.standard` của app (`@AppStorage` ở `SettingsView`,
  `RootView`, và `AppRefresh` đọc nó). Control chạy trong tiến trình của widget, không đọc được kho đó. Phải chuyển
  khoá sang App Group (và chuyển giá trị cũ sang) ở cả bốn chỗ, kể cả chỗ UI test xoá khoá giữa các lần chạy.
- Bật thông báo lần đầu phải **xin quyền** (`requestAuthorization`). Control không hiện được hộp thoại xin quyền;
  bật từ control khi chưa có quyền thì app nghĩ là đang bật nhưng không thông báo nào hiện ra.

## Nút trong widget: `Button(intent:)`

```swift
// CIAppWidget/JobSummaryWidget.swift
JobSummaryWidgetView(summary: entry.summary, layout: layout, seenFailureID: entry.seenFailureID) { failure in
    Button(intent: MarkFailureSeenIntent(jobID: failure.id)) {
        SeenButtonLabel(layout: layout)
    }
    .buttonStyle(.plain)
}
```

Widget không có `@State` hay hàm xử lý nút như màn hình trong app: widget chỉ là hình đã vẽ sẵn. Nút trong widget
mang theo một **App Intent** (kèm tham số, ở đây id job). Bấm nút thì:

1. iOS chạy `perform()` của intent. Mặc định nó chạy **trong tiến trình của widget extension**, không mở app (trừ
   khi intent có `openAppWhenRun`, hoặc là loại đặc biệt như `LiveActivityIntent`, `AudioPlaybackIntent`).
2. `perform()` trả về thì iOS **tự hỏi lại timeline** của widget (`getTimeline`). Tài liệu của Apple: bấm nút
   hay công tắc trong widget luôn dẫn tới một lần tải lại timeline. Nên intent không cần gọi
   `WidgetCenter.shared.reloadTimelines(ofKind:)`. Hàm đó dành cho khi **app** đổi dữ liệu mà widget đang hiện
   (app của ta dùng `reloadAllTimelines()` trong `WidgetSummaryPublisher`, Bài 11).
3. `getTimeline` đọc lại App Group, khung hình mới hiện "#107 · Đã xem".

```swift
// CIApp/Intents/MarkFailureSeenIntent.swift (biên dịch vào cả app lẫn widget)
struct MarkFailureSeenIntent: AppIntent {
    static var title: LocalizedStringResource { "Đánh dấu đã xem job lỗi" }
    static var isDiscoverable: Bool { false }   // không hiện trong app Phím tắt

    @Parameter(title: "Job")
    var jobID: String

    init() {}
    init(jobID: String) { self.jobID = jobID }

    func perform() async throws -> some IntentResult {
        SeenFailureStore.appGroup()?.markSeen(jobID)
        return .result()
    }
}
```

- `@Parameter`: iOS lưu tham số cùng nút lúc vẽ widget, rồi điền lại khi bấm. App Intents cần `init()` không tham
  số để làm việc đó.
- Tài liệu của Apple bảo thêm intent của nút vào **cả target widget lẫn target app** (`project.yml`: mục `sources`
  của `CIAppWidget` liệt kê file này). Dù vậy, như ở trên, nó vẫn chạy trong tiến trình widget.
- Có `Toggle(isOn:intent:)` cho công tắc trong widget; bài này chỉ cần nút.

### Giới hạn của intent chạy trong widget

- **Không có những gì app có**: không Keychain của app, không `ServerStore`, không `IntentNavigator`. Chỉ có
  module mà widget phụ thuộc (`CIShared`, `CIModels`, `CIWidgetUI`) và dữ liệu trong App Group.
- **Ngắn và nhanh**: extension chỉ được chạy một lúc rồi bị tắt. Tài liệu của Apple không ghi con số cụ thể, nhưng dặn làm xong
  mọi việc và lưu xong dữ liệu **trước khi** `perform()` trả về, vì iOS đọc lại trạng thái ngay sau đó. Ghi
  UserDefaults là việc đồng bộ, xong ngay.
- **Hai chương trình, hai khoá**: app ghi bản tóm tắt (`widget.jobSummary.v1`), widget ghi id đã xem
  (`widget.seenFailureID.v1`). Không bên nào ghi đè dữ liệu của bên kia.
- **Không có App Group** (cài bằng Apple ID miễn phí, Bài 11): widget hiện "Chưa có dữ liệu", nên không có nút.

### Trạng thái chờ: `invalidatableContent()`

Từ lúc bấm tới khi iOS vẽ xong khung hình mới có một khoảng trễ. Phần đánh dấu `.invalidatableContent()` được
iOS vẽ ở trạng thái "đang chờ cập nhật" trong lúc đó, để người dùng biết cú bấm đã được nhận. Apple dặn dùng có
chừng mực, chỉ cho phần sẽ đổi: ở đây là dòng job lỗi (widget nhỏ) và cột job lỗi (widget vừa).

### Quyết định hiện gì: logic thuần trong CIModels

`Packages/CIKit/Sources/CIModels/SeenFailure.swift`:

```swift
public enum SeenFailureStatus: Equatable, Sendable {
    case noFailure                    // không có job lỗi: không có gì để bấm
    case new(JobSummary.Failure)      // chưa xem: đỏ, có nút
    case seen(JobSummary.Failure)     // đã xem đúng job này: xám, không nút

    public init(summary: JobSummary?, seenFailureID: String?)
}
```

Chỉ giữ **một** id. Có job lỗi mới (id khác) thì nó tự hiện đỏ lại, không cần xoá id cũ. `SeenFailureStore` đọc
ghi id trong UserDefaults của App Group, giống `JobSummaryStore`. Cả hai nằm trong `CIModels` vì widget (ghi, đọc)
và app (vẽ ảnh trong unit test) cùng dùng, và có unit test chạy trên Windows
(`Packages/CIKit/Tests/CIModelsTests/SeenFailureTests.swift`).

Chạm vào chỗ khác của widget vẫn mở app như Bài 11 (`widgetURL`): có job lỗi thì mở chi tiết job đó, kể cả khi
đã bấm "Đã xem".

### Giao diện: nút do người gọi đưa vào

`JobSummaryWidgetView` (module `CIWidgetUI`) chỉ import SwiftUI, không biết App Intents. Nút được đưa vào từ ngoài
qua tham số generic:

```swift
public struct JobSummaryWidgetView<SeenButton: View>: View {
    public init(summary:layout:seenFailureID:seenButton:)   // có nút (Bài 27)
}
extension JobSummaryWidgetView where SeenButton == EmptyView {
    public init(summary:layout:)                              // không nút: vẽ y như Bài 11
}
```

- Widget đưa `Button(intent:)`. Unit test đưa `Button {}` thường bọc cùng `SeenButtonLabel`, nên ảnh trong test
  giống nút thật. `ImageRenderer` chỉ vẽ, không bấm.
- Init cũ giữ nguyên và không đưa nút thì đi đúng đường vẽ cũ: ảnh 19, 20 và ảnh mẫu `widget-vua` của Bài 22 không
  đổi (snapshot test `widget-vua` kiểm tra điều này trên CI khi đã có ảnh mẫu).
- Widget nhỏ hẹp nên nút chỉ có biểu tượng ✓ (có `accessibilityLabel` "Đã xem" cho VoiceOver). Widget vừa có nút
  chữ ở dòng dưới cùng, và lời nhắn lỗi bớt còn 2 dòng cho vừa khung.

## Control trong Trung tâm điều khiển (iOS 18)

```swift
// CIAppWidget/OpenJobsControl.swift
@available(iOS 18, *)
struct OpenJobsControl: ControlWidget {
    static let kind = AppIdentifiers.openJobsControl   // "io.github.dynonexsoft.ciapp.OpenJobsControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenJobsIntent()) {
                Label("Job CI", systemImage: "hammer.fill")
            }
        }
        .displayName("Mở job CI")
        .description("Mở app CI ở tab Job.")
    }
}
```

Control là một loại widget mới, nằm trong **cùng widget extension**: không timeline, không giao diện tuỳ ý, chỉ một
nút (`ControlWidgetButton`) hoặc một công tắc (`ControlWidgetToggle`, hành động là một `SetValueIntent`, giá
trị hiện tại đọc qua `ControlValueProvider`) với biểu tượng và chữ. iOS tự vẽ nó theo chỗ đặt (Trung tâm điều khiển, màn hình khoá, nút Tác vụ).

### Gộp vào WidgetBundle khi app chạy từ iOS 17

```swift
@main
struct CIAppWidgetBundle: WidgetBundle {
    var body: some Widget {
        JobSummaryWidget()
        BuildLiveActivity()
        if #available(iOS 18, *) {
            OpenJobsControl()
        }
    }
}
```

`ControlWidget` chỉ có từ iOS 18, nên kiểu `OpenJobsControl` gắn `@available(iOS 18, *)` và được thêm trong
`if #available`. Không nâng cả extension lên iOS 18: trên iOS 17 widget màn hình chính và Live Activity vẫn chạy,
chỉ không có control.

Lưu ý: với SDK của Xcode 16.0, `if #available` trong `WidgetBundle` làm extension lỗi trên iOS 17 (không hiện
widget nào). Apple xác nhận đã sửa từ Xcode 16.1 beta 3 (diễn đàn Apple Developer, thread 759670). CI dùng Xcode
26. CI chỉ có Simulator iOS 26 nên **nhánh iOS 17 không được CI kiểm tra**; muốn chắc thì cài lên iPhone iOS 17.

### Intent mở app: có mặt ở cả hai target

```swift
// CIApp/Intents/OpenJobsIntent.swift (biên dịch vào cả app lẫn widget)
#if !WIDGET_EXTENSION
import CIFeatures
import CIShared
#endif

struct OpenJobsIntent: AppIntent {
    static var openAppWhenRun: Bool { true }
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        IntentNavigator.open(.tab(.jobs))
        #endif
        return .result()
    }
}
```

- Intent có `openAppWhenRun` thì iOS mở app rồi chạy `perform()` **trong tiến trình của app**. Tài liệu
  "Creating controls to perform actions across the system" của Apple: muốn control mở được app thì intent phải
  thuộc **cả target app lẫn target widget**. Widget cần nó để dựng nút, app cần nó để chạy.
- Widget không phụ thuộc `CIFeatures` (nơi có `IntentNavigator`). Target widget đặt cờ biên dịch
  `WIDGET_EXTENSION` (`SWIFT_ACTIVE_COMPILATION_CONDITIONS` trong `project.yml`), nên bản biên dịch cho widget bỏ
  phần mở màn hình. Bản đó không bao giờ chạy `perform()`, chỉ để widget biết intent nào gắn vào nút.
- `IntentNavigator` là đường của Bài 11: app mở lạnh bởi nút thì link được giữ lại và mở ngay khi cửa sổ của app
  (`SceneRoot.swift`, Bài 30) đăng ký hàm mở link.
- `isDiscoverable = false`: intent có ở hai target, không cho hiện trong app Phím tắt (ở đó đã có "Mở job lỗi
  gần nhất").
- Apple còn gợi ý `OpenIntent` (intent có tham số `target` là một `AppEnum`) cho control mở app ở một màn hình.
  Ở đây chỉ có một đích là tab Job, nên dùng `openAppWhenRun` giống `OpenLatestFailedJobIntent` của Bài 11.

Trên iPhone (iOS 18): mở Trung tâm điều khiển, giữ tay ở chỗ trống → **Thêm control** → tìm **CI** → **Mở job CI**.

## Thử trên CI

| Kiểm tra | Ở đâu | Chạy trên |
| --- | --- | --- |
| Hiện gì theo id đã xem, kho App Group, hai khoá không ghi đè nhau | `Packages/CIKit/Tests/CIModelsTests/SeenFailureTests.swift` | Windows, Linux, CI macOS |
| Ảnh widget có nút: `37-widget-nut-nho.png`, `38-widget-nut-vua.png`; trạng thái đã xem vẽ được và không còn nút | `CIAppTests/WidgetSnapshotTests.swift` | CI macOS |
| Snapshot `widget-tuong-tac` (widget nhỏ có nút + widget vừa đã xem, sáng và tối) | `CIAppTests/ComponentSnapshotTests.swift` | CI macOS |
| Bản dịch "Đã xem", "Mở danh sách job" | `CIAppTests/LocalizationTests.swift` | CI macOS |
| Intent, control, `WidgetBundle` biên dịch được (cả app lẫn widget) | build của Xcode | CI macOS |

**Không có UI test** bấm nút trên widget hay control: XCUITest phải điều khiển màn hình chính (SpringBoard) để
thêm widget, thêm control vào Trung tâm điều khiển, rồi bấm. Các bước đó dựa vào vị trí trên màn hình và đổi theo
phiên bản iOS, nên chạy không ổn định trên Simulator của CI. Phần có thể sai (quyết định hiện gì, đọc ghi App
Group) đã có unit test; phần còn lại cần thử tay trên iPhone:

- Thêm widget, bấm ✓: dòng lỗi chuyển thành "#107 · Đã xem" mà app không mở lên.
- Mở app, để có job lỗi mới: widget lại hiện đỏ, có nút.
- iOS 18: thêm control "Mở job CI", bấm: app mở ở tab Job (kể cả khi app đang tắt hẳn).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [SeenFailure.swift](../Packages/CIKit/Sources/CIModels/SeenFailure.swift): `SeenFailureStatus` quyết định đỏ/xám/có nút; `SeenFailureStore` chỉ giữ **một** id, khoá riêng `widget.seenFailureID.v1`.
2. [SeenFailureTests.swift](../Packages/CIKit/Tests/CIModelsTests/SeenFailureTests.swift): `newerFailureIsNewAgain` (job lỗi mới thì đỏ lại), `doesNotTouchJobSummary` (hai khoá không ghi đè nhau).
3. [MarkFailureSeenIntent.swift](../CIApp/Intents/MarkFailureSeenIntent.swift): `@Parameter`, `init()` rỗng, `perform()` chỉ ghi App Group rồi trả về.
4. [JobSummaryWidget.swift](../CIAppWidget/JobSummaryWidget.swift): chỗ đưa `Button(intent:)` vào view và đọc `seenFailureID` trong timeline.
5. [JobSummaryWidgetView.swift](../Packages/CIKit/Sources/CIWidgetUI/JobSummaryWidgetView.swift): tham số generic `SeenButton`, `.invalidatableContent()`, `SeenButtonLabel`.
6. [OpenJobsControl.swift](../CIAppWidget/OpenJobsControl.swift) và [OpenJobsIntent.swift](../CIApp/Intents/OpenJobsIntent.swift): control iOS 18, `openAppWhenRun`, cờ `WIDGET_EXTENSION`.
7. [WidgetSnapshotTests.swift](../CIAppTests/WidgetSnapshotTests.swift): test chụp ảnh 37, 38 và `rendersSeenState`.

**Bài tập:**

1. *Làm hỏng logic.* Trong `SeenFailure.swift`, sửa `init(summary:seenFailureID:)` để luôn trả `.seen(failure)` khi có job lỗi.
   Chạy `swift test --package-path Packages/CIKit --filter SeenFailure`: những test nào đỏ, test nào vẫn xanh? Hoàn tác.
   Gợi ý: đọc tên các test đỏ (`unseenFailureShowsButton`, `newerFailureIsNewAgain`…) là biết hành vi nào vừa mất.
2. *Hai chương trình ghi cùng một khoá.* Đổi `SeenFailureStore.key` thành `JobSummaryStore.key`, chạy lại lệnh trên.
   Test nào bắt được, và trên iPhone thật lỗi này sẽ trông thế nào? Hoàn tác.
   Gợi ý: xem `doesNotTouchJobSummary`; `clear()` của kho này sẽ xoá luôn dữ liệu của kho kia.
3. *Mở rộng nhỏ.* Thêm vào `SeenFailureStatus` thuộc tính `failure: JobSummary.Failure?` (trả job lỗi cho cả `.new` lẫn
   `.seen`, `nil` khi `.noFailure`) và một test mới trong `SeenFailureTests.swift`. Chạy `swift test` như bài 1.
   Gợi ý: `switch self` với `case .new(let f), .seen(let f): f`.
4. *Xem trên CI.* Trong `SeenButtonLabel`, đổi biểu tượng `checkmark` thành `eye` (cả hai cỡ). Đẩy nhánh lên, mở PR:
   ảnh `37-widget-nut-nho.png`, `38-widget-nut-vua.png` trong bình luận ảnh của PR phải đổi, còn ảnh 19, 20 thì không.
   Gợi ý: ảnh 19, 20 dùng init không nút (`SeenButton == EmptyView`), nên không đi qua `SeenButtonLabel`.

**Tự kiểm tra:**

1. Bấm nút "Đã xem" thì `perform()` chạy trong tiến trình nào, và vì sao intent không cần gọi `reloadTimelines`?
2. Vì sao widget không làm được nút "Chạy lại job lỗi"?
3. Vì sao `SeenFailureStore` chỉ giữ một id mà không cần xoá id cũ khi có job lỗi mới?
4. `OpenJobsIntent` có ở cả hai target; vì sao bản biên dịch cho widget bỏ phần `IntentNavigator`?
5. Vì sao không có UI test bấm nút trên widget?

<details>
<summary>Đáp án ngắn</summary>

1. Trong tiến trình của widget extension (không mở app). Bấm nút trong widget luôn làm iOS hỏi lại timeline.
2. Cần API key (nằm trong Keychain của app) và máy chủ; widget chỉ đọc được App Group.
3. So id đã xem với id job lỗi gần nhất: id khác thì tự hiện đỏ lại, id cũ hết tác dụng.
4. Widget không phụ thuộc `CIFeatures`; bản của widget không bao giờ chạy `perform()` (intent có
   `openAppWhenRun` chạy trong app), chỉ cần để gắn vào nút.
5. Phải điều khiển SpringBoard theo vị trí trên màn hình, đổi theo bản iOS, không ổn định trên Simulator của CI.

</details>
