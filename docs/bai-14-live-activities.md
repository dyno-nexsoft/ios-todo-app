# Bài 14: Live Activity theo dõi build

[← Bài 13](bai-13-storekit.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 15 →](bai-15-swiftdata-offline.md)

Bắt đầu một build rồi khoá iPhone: màn hình khoá và Dynamic Island hiện job đang chạy, trạng thái, dòng log cuối và thời gian chạy. Job xong thì Live Activity hiện kết quả rồi tự gỡ.

Build chạy vài phút. Thông báo của [Bài 9](bai-09-thong-bao-va-deep-link.md) chỉ báo lúc xong, widget của [Bài 11](bai-11-widget-va-app-intents.md) không cập nhật liên tục. Live Activity dành cho đúng việc "đang diễn ra": liếc màn hình khoá là thấy build tới đâu, không phải mở app.

| Màn hình khoá | Dynamic Island (mở rộng) |
| :---: | :---: |
| <img src="screenshots/23-live-activity.png" width="360"> | <img src="screenshots/24-dynamic-island.png" width="360"> |

Bật trong **Cài đặt → Live Activity khi build** (mặc định tắt). Chạm vào Live Activity thì mở chi tiết job, bằng link `ciapp://job/<id>` của [Bài 9](bai-09-thong-bao-va-deep-link.md).

## Live Activity khác widget ở đâu

Cả hai đều do widget extension vẽ (`CIAppWidget/`, [Bài 11](bai-11-widget-va-app-intents.md)), nhưng:

| | Widget | Live Activity |
| --- | --- | --- |
| Ai tạo | người dùng thêm lên màn hình chính | app tạo bằng `Activity.request(...)` khi có việc đang diễn ra |
| Dữ liệu | extension đọc App Group | app (hoặc push từ máy chủ) gửi thẳng `ContentState` cho iOS |
| Sống bao lâu | mãi mãi | tối đa 8 giờ hoạt động, rồi tối đa 4 giờ nữa trên màn hình khoá sau khi kết thúc |
| Ở đâu | màn hình chính | màn hình khoá, Dynamic Island, banner trên iPhone không có Dynamic Island |

## Các mảnh ghép

| File | Thuộc | Làm gì |
| --- | --- | --- |
| `Packages/CIKit/Sources/CIModels/BuildActivity.swift` | app + widget | `BuildActivityAttributes` (job nào) và `ContentState` (trạng thái, dòng log, giờ bắt đầu/kết thúc), chọn dismissal policy. Logic thuần |
| `Packages/CIKit/Sources/CIModels/BuildActivity+ActivityKit.swift` | app + widget | `extension BuildActivityAttributes: ActivityAttributes {}` |
| `Packages/CIKit/Sources/CIWidgetUI/BuildActivityViews.swift` | app + widget | Giao diện: màn hình khoá, các mảnh của Dynamic Island (chỉ SwiftUI) |
| `Packages/CIKit/Sources/CIFeatures/LiveActivity/BuildActivityWatcher.swift` | app | Ánh xạ `Job` → `ContentState`, vòng cập nhật khi app đang mở. Logic thuần |
| `CIApp/LiveActivity/LiveBuildActivities.swift` | app | Gọi ActivityKit: `request`, `update`, `end` |
| `CIAppWidget/BuildLiveActivity.swift` | widget | `ActivityConfiguration`: màn hình khoá, `DynamicIsland`, `widgetURL` |
| `CIAppWidget/CIAppWidgetBundle.swift` | widget | `@main WidgetBundle`: widget của Bài 11 và Live Activity |

Như Bài 11: extension không `import CIApp` được, nên những gì hai bên cùng cần nằm trong module chung của package `CIKit` (từ Bài 21; trước đó là thư mục `CIApp/WidgetShared/` biên dịch vào cả hai target): dữ liệu ở `CIModels`, giao diện ở `CIWidgetUI`. Phần không phụ thuộc ActivityKit tách riêng để chạy `swift test` trên Windows.

### Info.plist và widget bundle

- `Config/CIApp-Info.plist` có `NSSupportsLiveActivities = YES`. Thiếu khoá này thì `ActivityAuthorizationInfo().areActivitiesEnabled` luôn là `false`, app không tạo được Live Activity nào.
- Một extension chỉ có một `@main`. Trước đây `@main` nằm trên widget `JobSummaryWidget`; nay là `CIAppWidgetBundle` gom các widget lại. Bài này thêm Live Activity; sau đó [Bài 27](bai-27-widget-tuong-tac.md) thêm nút Trung tâm điều khiển:

```swift
@main
struct CIAppWidgetBundle: WidgetBundle {
    var body: some Widget {
        JobSummaryWidget()
        BuildLiveActivity()
        if #available(iOS 18, *) {   // Bài 27
            OpenJobsControl()
        }
    }
}
```

## Dữ liệu: attributes và ContentState

```swift
struct BuildActivityAttributes: Codable, Hashable, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var phase: BuildActivityPhase      // queued, running, succeeded, failed, cancelled, unknown
        var lastLine: String?
        var startedAt: Date?
        var finishedAt: Date?
    }
    let jobID: String
    let runNumber: Int?
    let jobName: String                    // "Build ứng dụng", app dịch sẵn lúc bắt đầu
}
```

- **Attributes** không đổi trong suốt đời Live Activity: job nào, tên gì. **ContentState** là phần app cập nhật.
- `ContentState` không chứa cả `Job`: mỗi bản cập nhật tối đa 4 KB. Dòng log dài bị cắt còn 120 ký tự.
- Extension không dùng `JobState` (nằm trong module `CIModels`, [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift); tên hiển thị dịch được của nó ở `CIApp/Models/JobState+Title.swift`, chỉ có trong app), nên có kiểu riêng `BuildActivityPhase`. App ánh xạ `JobState` sang nó.
- Thời gian chạy dùng `Text(timerInterval: start...Date.distantFuture, countsDown: false)`: **iOS tự đếm**, app không cần gửi bản cập nhật mỗi giây. Job xong thì `pauseTime:` dừng đồng hồ ở tổng thời gian chạy.

## Cập nhật khi app đang mở

1. Bấm **Build** ở tab Build. `BuildView` thấy job vừa tạo, gọi `LiveBuildActivities.start(for:)` → `Activity.request(...)`. iOS chỉ cho bắt đầu Live Activity khi app đang ở trên màn hình.
2. `RootView` chạy `BuildActivityWatcher` trong `.task(id:)` khi công tắc bật. Cứ 3 giây, watcher đọc danh sách Live Activity đang hiện (`Activity.activities`), hỏi máy chủ trạng thái job của từng cái:
   - trạng thái đổi, hoặc bản hiện tại sắp "cũ": `activity.update(...)`;
   - không đổi gì: thôi, không gửi (iOS giới hạn số lần cập nhật);
   - job xong: `activity.end(..., dismissalPolicy:)`;
   - job không còn trên máy chủ (404, hoặc đã đổi máy chủ): gỡ ngay.
3. Watcher không tự nhớ job nào: danh sách nằm trong ActivityKit. App bị tắt hẳn rồi mở lại vẫn cập nhật tiếp các Live Activity cũ.

Tắt công tắc thì app gỡ mọi Live Activity của nó, vì sẽ không cập nhật chúng nữa.

Live Activity không cần xin quyền như thông báo, nhưng người dùng có thể tắt nó cho riêng app trong Cài đặt của
iPhone. Khi đó bật công tắc trong app cũng vô ích. Vì vậy mỗi lần bật, và mỗi lần mở trang Cài đặt của app,
`SettingsView` kiểm tra `LiveBuildActivities.areEnabled` (`ActivityAuthorizationInfo().areActivitiesEnabled`).
Nếu bị tắt thì công tắc tự gạt về tắt, chú thích đổi thành "Live Activity của app đang bị tắt trong Cài đặt của
iPhone." và hiện nút **Mở Cài đặt** (`UIApplication.openSettingsURLString`).

### Dismissal policy: ở lại bao lâu sau khi xong

| Kết quả | Policy | Vì sao |
| --- | --- | --- |
| Thành công | `.after(bây giờ + 15 phút)` | đủ để liếc thấy kết quả |
| Lỗi | `.default` (iOS giữ tối đa 4 giờ) | cần thấy và chạm vào để xem lỗi |
| Huỷ | `.immediate` | thường do chính bạn huỷ |
| Job biến mất | `.immediate` | đừng để màn hình khoá hiện "Đang chạy" mãi |

### Stale date

Mỗi bản cập nhật kèm `staleDate` 2 phút sau. Quá hạn mà không có bản mới (app đã vào nền, iOS dừng vòng lặp), iOS báo `context.isStale = true` và màn hình khoá hiện "Chưa cập nhật. Mở app CI để xem trạng thái mới." thay vì để người dùng tin rằng job vẫn đang chạy. Khi app đang mở, watcher tự gửi lại bản cập nhật trước khi hết hạn.

## Khi app đã đóng: push của ActivityKit

App vào nền thì iOS tạm dừng nó, vòng lặp ngừng, Live Activity đứng yên. Muốn cập nhật lúc đó, **máy chủ** phải gửi push của ActivityKit qua APNs:

1. App bắt đầu Live Activity với `pushType: .token`, đọc `activity.pushTokenUpdates` rồi gửi token lên máy chủ.
2. Máy chủ gửi push tới APNs với header `apns-push-type: liveactivity` và `apns-topic: io.github.dynonexsoft.ciapp.push-type.liveactivity`, nội dung như [`ci/live-activity-push.apns`](../ci/live-activity-push.apns):

```json
{
  "aps": {
    "timestamp": 1800006060,
    "event": "end",
    "content-state": { "phase": "succeeded", "lastLine": "Succeeded", "startedAt": 821698765, "finishedAt": 821698860 },
    "dismissal-date": 1800006960,
    "alert": { "title": "#111 · Thành công", "body": "Build ứng dụng" }
  }
}
```

- `event`: `update` hoặc `end`. `content-state` phải đúng các khoá của `ContentState`, nếu không iOS bỏ qua push.
- Ngày bên trong `content-state` theo cách mã hoá mặc định của `JSONDecoder`: **số giây tính từ 1/1/2001**, không phải Unix time. Còn `timestamp`, `dismissal-date`, `stale-date` của `aps` thì là Unix time. Unit test `decodesPushContentState` kiểm tra đúng chuỗi JSON này.

Gửi push qua APNs cần **tài khoản Apple Developer trả phí** (khoá APNs) và một máy chủ giữ token. App này cài bằng Sideloadly với Apple ID miễn phí, nên chỉ dùng `pushType: nil` và cập nhật khi app đang mở. File mẫu chỉ để xem định dạng; CI không gửi nó.

## Swift 6: `Activity` không Sendable

Trong SDK, `Activity` là class **không** `Sendable`. `update(_:)` và `end(_:dismissalPolicy:)` là hàm `async` không gắn actor (từ Xcode 26.4, thông báo lỗi của trình biên dịch gọi chúng là `@concurrent`). Cách viết hay gặp:

```swift
@MainActor final class Tracker {
    var activity: Activity<BuildActivityAttributes>?
    func finish() async {
        await activity?.end(nil, dismissalPolicy: .immediate)   // lỗi biên dịch
    }
}
```

Trình biên dịch báo *Sending 'activity' risks causing data races*: đối tượng thuộc main actor bị đưa sang chạy ở luồng khác. Bài này tránh lỗi đó bằng cách **không giữ `Activity` ở đâu cả**:

- App chỉ giữ `id` (chuỗi, `Sendable`). `RunningBuildActivity` chỉ chứa dữ liệu `Sendable`.
- `LiveBuildActivities` là struct không gắn actor. Mỗi hàm `async` của nó tìm lại đối tượng trong `Activity.activities` rồi gọi `update`/`end` ngay. Đối tượng là biến cục bộ, chưa thuộc actor nào, nên không vi phạm gì.
- `Activity.request(...)` là hàm đồng bộ, gọi từ main actor (`BuildView`) và chỉ đọc `activity.id`.
- `ActivityContent` và `ActivityUIDismissalPolicy` là `Sendable`.

Nhờ protocol `BuildActivityManaging`, watcher không biết ActivityKit: unit test thay bằng một `actor` ghi lại.

## Thử trên CI

- **Unit test** (`Packages/CIKit/Tests/CIFeaturesTests/LiveActivityTests.swift`, chạy cả trên Windows): ánh xạ `Job` → `ContentState` (bỏ emoji, ưu tiên lý do lỗi, cắt dòng dài), tên `#111 · Build ứng dụng`, deep link, dismissal policy (`BuildActivityDismissalTests`), khi nào cần cập nhật (`updatesOnlyWhenChangedOrAboutToGoStale`), đọc JSON `content-state` của push (`decodesPushContentState`), watcher với máy chủ giả lập (`BuildActivityWatcherTests`): cập nhật, kết thúc, gỡ job không còn.
- **Ảnh** (`CIAppTests/LiveActivitySnapshotTests.swift`): giống ảnh widget, test vẽ thẳng view của Live Activity bằng `ImageRenderer` thành `23-live-activity.png` (`rendersLockScreen`) và `24-dynamic-island.png` (`rendersExpandedDynamicIsland`); `rendersEveryPhase` vẽ thử mọi trạng thái nhưng không lưu ảnh. Thẻ màn hình khoá và "viên thuốc" đen của Dynamic Island được làm lại gần giống.
- **UI test** (`CIAppUITests/LiveActivityTests.swift`, `testBuildWithLiveActivityFinishes`): bật công tắc, bắt đầu build với `-fast-demo-jobs`, chờ job chạy xong, kiểm tra app vẫn chạy và công tắc vẫn bật. Test không đọc màn hình khoá: nó thuộc SpringBoard và XCUITest không có cách ổn định để khoá Simulator rồi đọc Live Activity.

Trên Mac có Xcode: chạy app trên Simulator iPhone có Dynamic Island, bật công tắc, bắt đầu build, rồi về màn hình chính (Dynamic Island thu gọn) hoặc bấm ⌘L để khoá máy.

## Giới hạn

| Việc | Windows | CI (Simulator) | Cần thêm |
| --- | :---: | :---: | --- |
| `ContentState`, dismissal policy, watcher, đọc JSON push | `swift test` | có | |
| Hình màn hình khoá, Dynamic Island | | vẽ bằng `ImageRenderer`, ảnh 23, 24 | |
| Live Activity thật trên màn hình khoá, Dynamic Island | | không (UI test không đọc được SpringBoard) | iPhone thật (cài bằng Sideloadly) hoặc Simulator trên Mac |
| Cập nhật khi app đã đóng (push ActivityKit) | | không | tài khoản Apple Developer trả phí (khoá APNs) và máy chủ giữ push token |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [BuildActivity.swift](../Packages/CIKit/Sources/CIModels/BuildActivity.swift): attributes và `ContentState`, `staleInterval`, `BuildActivityDismissal.forPhase`.
2. [BuildActivityWatcher.swift](../Packages/CIKit/Sources/CIFeatures/LiveActivity/BuildActivityWatcher.swift): `ContentState(job:)`, `needsUpdate`, `check()` xử lý 404, job xong, job đang chạy.
3. [LiveBuildActivities.swift](../CIApp/LiveActivity/LiveBuildActivities.swift): không giữ `Activity`, mỗi lần tìm lại trong `Activity.activities`.
4. [BuildActivityViews.swift](../Packages/CIKit/Sources/CIWidgetUI/BuildActivityViews.swift): `Text(timerInterval:)`, dòng nhắc khi `isStale`.
5. [BuildLiveActivity.swift](../CIAppWidget/BuildLiveActivity.swift) và [CIAppWidgetBundle.swift](../CIAppWidget/CIAppWidgetBundle.swift): `ActivityConfiguration`, `DynamicIsland`, một `@main` cho cả extension.
6. [live-activity-push.apns](../ci/live-activity-push.apns) và [LiveActivityTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/LiveActivityTests.swift): định dạng push và test `decodesPushContentState`.

**Bài tập:**

1. Phá hợp đồng với push: trong `BuildActivity.swift`, đổi `case succeeded` thành `case succeeded = "success"`. Chạy `swift test --package-path Packages/CIKit --filter BuildActivityContentTests`.
   Gợi ý: `decodesPushContentState` đỏ vì JSON gửi `"phase": "succeeded"`. Đổi tên trong code là phải đổi cả máy chủ gửi push.
2. Phá xử lý job biến mất: trong `BuildActivityWatcher.check(now:)`, xoá khối `catch CIError.server(404, _, _) { … }`. Chạy `swift test --package-path Packages/CIKit --filter BuildActivityWatcherTests`.
   Gợi ý: `endsActivityOfMissingJob` đỏ. Lỗi 404 rơi xuống nhánh "lỗi mạng, thử lại sau", nên màn hình khoá hiện "Đang chạy" tới 8 giờ.
3. Mở rộng: cho job thành công ở lại 30 phút thay vì 15. Sửa `successLinger` trong `BuildActivity.swift`, chạy `swift test --package-path Packages/CIKit --filter BuildActivity` (cả ba suite trong `LiveActivityTests.swift` đều bắt đầu bằng `BuildActivity`).
   Gợi ý: hai test viết cứng `15 * 60` (`successLingersFifteenMinutes`, `updatesThenEndsWhenBuildFinishes`) sẽ đỏ: sửa cả test (và tên test), cả bảng "Dismissal policy" trong bài này.
4. Xem dòng nhắc "Chưa cập nhật": trong `CIAppTests/LiveActivitySnapshotTests.swift`, test `rendersLockScreen`, truyền thêm `isStale: true` vào `BuildActivityLockScreenView(...)`. Push nhánh, so ảnh `23-live-activity` trong PR với `docs/screenshots/`.
   Gợi ý: dòng nhắc chỉ hiện khi job chưa xong (`!state.phase.isFinished`). Xem xong thì trả test về như cũ để ảnh 23 trong `docs/` không đổi.

**Tự kiểm tra:**

1. Live Activity khác widget ở những điểm nào (ai tạo, dữ liệu đến từ đâu, sống bao lâu)?
2. Attributes và `ContentState` khác nhau thế nào? Vì sao `ContentState` không chứa cả `Job`?
3. Vì sao app không cần gửi bản cập nhật mỗi giây để đồng hồ thời gian chạy nhảy số?
4. `staleDate` giải quyết vấn đề gì khi app đã vào nền?
5. Vì sao app chỉ giữ `id` của Live Activity mà không giữ đối tượng `Activity`?
