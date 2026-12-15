# Bài 23: Chạy nền và tìm job bằng Spotlight

[← Bài 22](bai-22-snapshot-va-hieu-nang.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 24 →](bai-24-ai-tren-may.md)

Trước bài này, app chỉ biết job xong khi **đang mở**: vòng theo dõi `JobWatcher` (Bài 9) hỏi máy chủ mỗi 5 giây,
rời app là ngừng. Bấm Build rồi khoá máy thì không có thông báo nào, và widget đứng yên với số cũ. Push thật cần
máy chủ gửi qua APNs và tài khoản trả phí (Bài M3), nên bài này dùng hai cách iOS cho sẵn, không cần máy chủ
làm gì thêm. Cùng lúc, job được đưa vào Spotlight để tìm từ màn hình chính mà không phải mở app trước.

Hai việc app làm được **khi không mở**:

| Việc | Người dùng thấy | Framework |
| --- | --- | --- |
| **Làm mới nền** | App đã đóng, build xong vẫn có banner `#111 · Thành công`; widget hiện số job mới | BackgroundTasks (`BGAppRefreshTask`), SwiftUI `.backgroundTask` |
| **Tìm job bằng Spotlight** | Vuốt xuống ở màn hình chính, gõ "Chạy test" hay "#107": ra job; chạm vào thì app mở đúng job đó | Core Spotlight (`CSSearchableIndex`, `CSSearchableItem`) |

Cả hai chạy được trên Simulator và iPhone cài bằng Apple ID miễn phí, không cần máy chủ gửi push.

## Làm mới nền

### iOS quyết định khi nào chạy

App **xin**, iOS **quyết**:

1. Rời app (`scenePhase == .background`), app gửi một `BGAppRefreshTaskRequest` với `earliestBeginDate` = 15 phút sau (`AppRefresh.schedule`).
2. Từ mốc đó trở đi, **khi nào iOS thấy hợp lý**, iOS mở app ở chế độ nền (không hiện gì trên màn hình) và gọi closure của `.backgroundTask(.appRefresh(…))`.
3. App hỏi máy chủ, báo job vừa xong, cập nhật widget, rồi xin lịch cho lần sau.

`earliestBeginDate` chỉ là **mốc sớm nhất**, không phải giờ hẹn. iOS dựa vào pin, mạng, chế độ Nguồn điện thấp, và **thói quen của bạn**: app hay mở thì được đánh thức thường hơn, app lâu không mở có khi cả ngày không được chạy. Người dùng còn tắt được hẳn trong Cài đặt → Cài đặt chung → Làm mới ứng dụng trong nền. Vuốt app khỏi màn hình đa nhiệm thì iOS cũng thường không đánh thức app nữa cho tới lần mở sau.

Mỗi lần chạy có khoảng **30 giây**. Hết giờ thì SwiftUI huỷ Task đang chạy (yêu cầu mạng dừng theo). Vì vậy `AppRefresh.handle` xin lịch lần sau **ngay từ đầu**, và `BackgroundRefresher` ghi "lần thấy" **trước** khi gửi thông báo.

### Khai báo

`Config/CIApp-Info.plist`:

| Khoá | Giá trị | Vì sao |
| --- | --- | --- |
| `BGTaskSchedulerPermittedIdentifiers` | `io.github.dynonexsoft.ciapp.refresh` | Tên tác vụ app được phép lên lịch. Trùng `BackgroundRefresh.taskIdentifier`; thiếu thì `submit` báo lỗi |
| `UIBackgroundModes` | `fetch` | Chế độ nền "Background fetch", bắt buộc cho `BGAppRefreshTask` |

Unit test `BackgroundInfoPlistTests` (CI) đọc Info.plist của app đã build để chắc hai khoá này có mặt.

### SwiftUI và Swift 6

```swift
// CIApp.swift
WindowGroup { … }
    .backgroundTask(.appRefresh(BackgroundRefresh.taskIdentifier)) { [store] in
        await AppRefresh.handle(store: store)
    }
```

- `.backgroundTask` (iOS 16) gắn vào **Scene**, không phải View. SwiftUI tự đăng ký tác vụ với `BGTaskScheduler`, gọi closure, và báo iOS "xong" khi closure trả về. Không cần `BGTaskScheduler.register` hay AppDelegate như cách cũ.
- Closure có kiểu `@Sendable (Void) async -> Void` và **không chạy trên main actor** (khác `.task` của View). Vì vậy closure chỉ giữ `store` (class `@MainActor`, tự là `Sendable`) chứ không giữ `self`, rồi `await` sang main actor bằng `AppRefresh.handle`.
- `BGTaskScheduler` và `BGAppRefreshTaskRequest` chỉ dùng trong các hàm `@MainActor` của `AppRefresh`, không chuyền sang luồng khác, nên không phụ thuộc chúng có `Sendable` hay không.
- `UIApplication.beginBackgroundTask` (xin thêm thời gian lúc vừa vào nền) có expiration handler kiểu `@MainActor @Sendable`: `ExtraBackgroundTime` là class `@MainActor` để handler giữ được nó và gọi `end()`.

### "Lần thấy": biết job nào MỚI xong

So danh sách job lúc này với danh sách lần trước, như vòng theo dõi của [Bài 9](bai-09-thong-bao-va-deep-link.md). Khác ở chỗ lần trước có thể là **vài giờ trước, trong một tiến trình khác** (app đã bị tắt), nên phải lưu xuống máy:

```
SeenJobs { unfinishedIDs: ["j-demo-108", "j-demo-111"], seenAt: 10:02 }   ← UserDefaults
```

| Ai | Đọc | Ghi |
| --- | --- | --- |
| `JobWatcher` (app đang mở, mỗi 5 giây) | ✓ | ✓ |
| `AppRefresh.sceneEnteredBackground` (vừa rời app: hỏi lần cuối) | ✓ | ✓ |
| `BackgroundRefresher` (iOS đánh thức app) | ✓ | ✓ |

Dùng chung một bản nên mỗi job chỉ được báo **một lần**, dù bên nào thấy trước. Vòng theo dõi chỉ chạy khi app không ở nền; ở nền thì việc báo do làm mới nền đảm nhận.

Quy tắc (code thuần, test trên Windows):

- Chưa có lần thấy (lần đầu, vừa đổi máy chủ, vừa bật công tắc thông báo): chỉ ghi nhận, không báo.
- Lần thấy cũ hơn **24 giờ**: không báo (`SeenJobs.maximumAge`), tránh dội thông báo về job xong từ hôm kia.
- Công tắc "Báo khi job xong" tắt: không báo, nhưng vẫn cập nhật widget.
- Một lần chạy báo tối đa **5 job**, job lỗi trước (`BackgroundRefresh.jobsToNotify`).
- Mất mạng: giữ nguyên lần thấy cũ để lần sau so.

### So với push thật (Bài M3)

| | Làm mới nền (bài này) | Push qua APNs (Bài M3) |
| --- | --- | --- |
| Ai khởi động | iOS, theo lịch app xin | Máy chủ, ngay khi job xong |
| Độ trễ | 15 phút tới vài giờ, có khi không chạy | Vài giây |
| Máy chủ cần làm gì | Không gì | Gửi push qua APNs (khoá `.p8`) hoặc Firebase Cloud Messaging |
| Tài khoản Apple | Apple ID miễn phí | Apple Developer trả phí |
| App bị vuốt tắt | Thường không chạy nữa | Banner vẫn hiện (iOS hiện, không cần app) |
| Pin | iOS tự cân đối | Gần như không tốn |

Làm mới nền là **lưới an toàn** khi chưa có push, không thay được push. Push giả lập bằng `xcrun simctl push` đã có từ Bài 9 ([Thông báo và deep link](bai-09-thong-bao-va-deep-link.md)).

## Tìm job bằng Spotlight

### Ghi vào chỉ mục

Mỗi lần danh sách job đổi (tải trang đầu, tự làm mới, cuộn thêm, bản đã lưu), `JobsViewModel` gọi `JobSpotlightIndexer.update`:

1. `JobSpotlight.entry` (code thuần) đổi mỗi job thành nội dung tìm kiếm:

   | Thuộc tính | Ví dụ |
   | --- | --- |
   | `title` | `#107 · Chạy test` (tên dễ đọc theo ngôn ngữ của app) |
   | `contentDescription` | `Lỗi · feature/sync` (trạng thái, nhánh) |
   | `keywords` | `j-demo-107`, `xcode.test`, `Chạy test`, `#107`, `107`, `Lỗi`, `feature/sync` |
   | `uniqueIdentifier` | `ciapp://job/j-demo-107` (chính deep link của job) |
   | `domainIdentifier` | `jobs` |

2. Chỉ những mục **mới hoặc đã đổi** (đang chạy → thành công) mới được ghi lại: danh sách tự làm mới mỗi 5 giây, Spotlight không phải làm lại cả 30 mục.
3. `CoreSpotlightIndex` đổi thành `CSSearchableItem` (`CSSearchableItemAttributeSet(contentType: .text)`) rồi gọi `CSSearchableIndex.default().indexSearchableItems`.

Chỉ mục nằm trên máy, do iOS giữ, nhưng **ai cầm máy cũng thấy** trên màn hình chính. Vì vậy chỉ ghi số, tên, trạng thái, nhánh; **không bao giờ** ghi địa chỉ máy chủ, API key, người tạo job, máy build hay nội dung log (unit test `containsOnlyJobSummary` kiểm tra).

Ngắt kết nối hay đổi máy chủ (`store.connection` đổi): RootView xoá cả domain `jobs` (`deleteSearchableItems(withDomainIdentifiers:)`), vì job của máy cũ không còn mở được.

Swift 6: `CoreSpotlightIndex` dùng bản có completion handler, closure đánh dấu `@Sendable` rõ ràng và chỉ ghi log. Closure viết trong code `@MainActor` mà không có `@Sendable` thì bị coi là thuộc main actor; Core Spotlight gọi nó ở luồng khác và Swift 6 dừng app. Closure cũng không giữ mảng `CSSearchableItem` (không `Sendable`), chỉ giữ con số.

### Chạm vào kết quả

iOS mở app với một `NSUserActivity` loại `CSSearchableItemActionType`, id của mục nằm trong `userInfo[CSSearchableItemActivityIdentifier]`:

```swift
// RootView.swift
.onContinueUserActivity(JobSpotlight.openActivityType) { activity in   // = CSSearchableItemActionType
    openActivity(activity)   // → JobActivity.deepLink(from:) → router.open(.job(id:)), chung với Handoff (Bài 30)
}
```

RootView không import CoreSpotlight: hằng số `CSSearchableItemActionType` được đưa ra qua `JobSpotlight.openActivityType` trong CoreSpotlightIndex.swift. File import cả SwiftUI lẫn framework khác dễ gặp tên trùng (SwiftUI có `Transaction`, `Animation`, `Text`, `Image`…), nên chỉ những file thật sự cần mới import cả hai: ở bài này chỉ có CIApp.swift (SwiftUI + BackgroundTasks, không gõ tên kiểu nào của BackgroundTasks).

Id của mục chính là deep link, nên app mở job bằng **đúng đường** của link `ciapp://job/…` và thông báo (`AppRouter.open`): chuyển sang tab Job, mở chi tiết, trên iPad thì vào cột phải.

### Vì sao không dùng App Intents `IndexedEntity`

iOS 18 có `IndexedEntity`: một `AppEntity` tự vào Spotlight và dùng được cả trong Siri, Phím tắt. App vẫn hỗ trợ iOS 17, và job chỉ cần tìm rồi mở, nên Core Spotlight là đủ và chạy trên mọi phiên bản. Khi nâng lên iOS 18, có thể đổi job thành `AppEntity` + `IndexedEntity` (xem [Widget và App Intents](bai-11-widget-va-app-intents.md) cho App Intents).

## Test trên CI và giới hạn

| Test | Chạy ở đâu | Kiểm tra |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/BackgroundRefreshTests.swift` | Windows (`swift test`) và CI | Lần thấy (chỉ id job chưa xong, quá 24 giờ thì bỏ), chọn job cần báo, giờ lên lịch; một lần làm mới nền với máy chủ demo: lần đầu chỉ ghi nhận, build xong thì báo và cập nhật widget, công tắc tắt thì không báo, mất mạng giữ lần thấy cũ; không báo trùng với vòng theo dõi lúc app mở |
| `Packages/CIKit/Tests/CIFeaturesTests/SpotlightTests.swift` | Windows và CI | Job → tiêu đề, mô tả, từ khoá; không có địa chỉ máy chủ, người tạo, máy build; id ↔ deep link, id lạ bị bỏ qua; chỉ ghi job mới hoặc đã đổi; ViewModel ghi chỉ mục sau khi tải |
| `CIAppTests/BackgroundInfoPlistTests.swift` | CI | Info.plist có `BGTaskSchedulerPermittedIdentifiers` và `UIBackgroundModes` = `fetch` |
| `CIAppTests/SpotlightActivityTests.swift` | CI | `NSUserActivity` của kết quả Spotlight → đúng job; loại activity khác thì bỏ qua |
| `CIAppUITests/BackgroundRefreshTests.swift` (`BackgroundRefreshTests`) | CI (máy `flows`) | Bật thông báo, build, về màn hình chính lúc job còn chờ; banner `#111` hiện trên màn hình chính; bấm banner mở job. Ảnh `34-lam-moi-nen` |
| `CIAppUITests/BackgroundRefreshTests.swift` (`SpotlightOpenTests`) | CI (máy `flows`) | Mở app như khi chạm kết quả Spotlight của job #105, từ tab Cài đặt: app sang tab Job và mở đúng job. Ảnh `33-spotlight` |

**Giới hạn**, cần biết khi đọc kết quả CI:

- **Simulator không tự chạy `BGAppRefreshTask`**, và không có lệnh `simctl` nào ép nó chạy. Lệnh giả lập của Apple (bên dưới) chỉ gõ được trong LLDB khi app đang dừng ở debugger. Vì vậy UI test mở app với `-ui-test-background-refresh`: vào nền thì app xin thêm thời gian (`beginBackgroundTask`), chờ 10 giây rồi **tự gọi `AppRefresh.handle`**, đúng hàm iOS gọi khi đánh thức app. Test chứng minh đường xử lý (hỏi máy chủ, so lần thấy, báo, bấm banner mở job), **không** chứng minh iOS sẽ đánh thức app lúc nào.
- `BGTaskScheduler.submit` trên Simulator thường báo lỗi "unavailable": app chỉ ghi log (category `background`), không ảnh hưởng gì.
- **Spotlight thật** trên SpringBoard không được thử: kết quả hiện ra lúc có lúc không, tuỳ lúc iOS ghi xong chỉ mục. UI test dựng đúng `NSUserActivity` iOS đưa cho app (`-ui-test-spotlight-result j-demo-105`) rồi đi qua cùng hàm của `.onContinueUserActivity`. Đường mở bằng deep link thì `DeepLinkTests` đã kiểm tra từ Bài 9.

## Thử bằng Xcode (khi có Mac)

**Làm mới nền**, trên iPhone thật hoặc Simulator:

1. Chạy app từ Xcode, kết nối máy chủ (dữ liệu mẫu cũng được), bật "Báo khi job xong", bấm Build.
2. Về màn hình chính (app vào nền, đã xin lịch).
3. Xcode → Debug → Pause (hoặc nút ⏸), rồi gõ trong ô `(lldb)`:

   ```
   e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"io.github.dynonexsoft.ciapp.refresh"]
   ```

4. Bấm Continue (▶). iOS gọi tác vụ như khi tự đánh thức app. Xem log trong Console.app, lọc subsystem `io.github.dynonexsoft.ciapp`, category `background`.

Lệnh bắt đầu bằng `_` là API riêng của Apple, **chỉ dùng khi debug**, không bao giờ để trong code.

**Spotlight**: chạy app, mở tab Job cho danh sách tải xong, về màn hình chính, vuốt xuống và gõ "Chạy test" hoặc "#107". Chạm vào kết quả: app mở chi tiết job. Ngắt kết nối trong Cài đặt rồi tìm lại: job không còn.

## File

| File | Nội dung |
| --- | --- |
| `Packages/CIKit/Sources/CIFeatures/Background/BackgroundRefresh.swift` | Logic thuần: identifier, giờ lên lịch, chọn job cần báo, `BackgroundRefresher` (một lần làm mới nền) |
| `CIApp/Background/AppRefresh.swift` | BackgroundTasks + UIKit: lên lịch, xử lý khi iOS đánh thức, hỏi lần cuối khi vào nền, giả lập cho UI test |
| `Packages/CIKit/Sources/CIFeatures/Notifications/SeenJobs.swift` | "Lần thấy" job (logic + lưu trong UserDefaults) |
| `Packages/CIKit/Sources/CIFeatures/Notifications/JobWatcher.swift` | Vòng theo dõi lúc app mở, nay dùng chung lần thấy |
| `Packages/CIKit/Sources/CIFeatures/Spotlight/JobSpotlight.swift` | Logic thuần: Job → nội dung tìm kiếm, id ↔ deep link, chỉ ghi mục đổi |
| `CIApp/Spotlight/CoreSpotlightIndex.swift` | Core Spotlight: ghi, xoá chỉ mục, đọc `NSUserActivity` |
| `CIApp/App/CIApp.swift` | `.backgroundTask(.appRefresh(…))` |
| `CIApp/App/RootView.swift` | Vào nền → `AppRefresh`; `.onContinueUserActivity`; đổi máy chủ → xoá chỉ mục và lần thấy |
| `Config/CIApp-Info.plist` | `BGTaskSchedulerPermittedIdentifiers`, `UIBackgroundModes` |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [SeenJobs.swift](../Packages/CIKit/Sources/CIFeatures/Notifications/SeenJobs.swift): "lần thấy", `maximumAge`, `JobWatch.newlyFinished`.
2. [BackgroundRefresh.swift](../Packages/CIKit/Sources/CIFeatures/Background/BackgroundRefresh.swift): `earliestBeginDate`, `jobsToNotify`, `BackgroundRefresher` (một lần làm mới nền).
3. [AppRefresh.swift](../CIApp/Background/AppRefresh.swift): `BGAppRefreshTaskRequest`, `handle`, giả lập cho UI test, `ExtraBackgroundTime`.
4. [CIApp.swift](../CIApp/App/CIApp.swift): `.backgroundTask(.appRefresh(…))` gắn vào Scene, closure chỉ giữ `store`.
5. [JobSpotlight.swift](../Packages/CIKit/Sources/CIFeatures/Spotlight/JobSpotlight.swift): Job → tiêu đề, mô tả, từ khoá; id = deep link.
6. [CoreSpotlightIndex.swift](../CIApp/Spotlight/CoreSpotlightIndex.swift) và [RootView.swift](../CIApp/App/RootView.swift): ghi/xoá chỉ mục, `.onContinueUserActivity`.

**Bài tập:**

1. **Đổi giới hạn thông báo.** Trong `BackgroundRefresh.swift`, đổi `maximumNotifications = 5` thành `3`. Chạy
   `swift test --package-path Packages/CIKit --filter BackgroundRefreshRuleTests`: `failedFirstAndLimited` đỏ.
   Sửa kỳ vọng trong test cho khớp số mới, rồi trả cả hai về như cũ.
   Gợi ý: test so cả danh sách id lẫn `count`; dòng nào đỏ, dòng nào vẫn xanh?
2. **Làm lộ dữ liệu vào Spotlight.** Trong `JobSpotlight.entry`, thêm `job.createdBy` vào mảng `candidates`.
   Chạy `--filter JobSpotlightEntryTests`: `containsOnlyJobSummary` đỏ, báo "Chỉ mục chứa taylor".
   Gợi ý: đọc lại đoạn "ai cầm máy cũng thấy" ở trên để biết vì sao test này tồn tại.
3. **Lệch một giây.** Trong `SeenJobs.swift`, đổi `<= Self.maximumAge` thành `<`. Chạy `--filter SeenJobsTests`:
   `ignoresStaleBaseline` đỏ ở mốc đúng 24 giờ.
   Gợi ý: test thử cả `maximumAge` và `maximumAge + 1`: đây là cách test biên (boundary).
4. **Mở rộng: tìm theo nền tảng.** Thêm giá trị `actionParams["platform"]` (ví dụ `"iPhone"`) vào từ khoá, sau
   nhánh. Cập nhật kỳ vọng `keywords` trong `titleDescriptionAndKeywords` và chạy `--filter JobSpotlight`
   (khớp cả `JobSpotlightEntryTests` lẫn `JobSpotlightIndexerTests`).
   Đẩy nhánh lên: `SpotlightOpenTests` và ảnh `33-spotlight` vẫn như cũ.
   Gợi ý: làm giống cách đọc `branch` (chỉ lấy `.string` khác rỗng); `contentDescription` không cần đổi.

**Tự kiểm tra:**

1. `earliestBeginDate` có phải giờ app chắc chắn được chạy không? iOS dựa vào gì để quyết định?
2. Vì sao "lần thấy" phải lưu trong UserDefaults, và vì sao `JobWatcher` với làm mới nền dùng chung một bản?
3. Closure của `.backgroundTask` chạy trên actor nào? Vì sao nó chỉ giữ `store` mà không giữ `self`?
4. Vì sao id của mục Spotlight là deep link `ciapp://job/…`?
5. UI test `BackgroundRefreshTests` chứng minh điều gì, và **không** chứng minh điều gì?

<details>
<summary>Gợi ý trả lời</summary>

1. Không, chỉ là mốc sớm nhất; iOS xét pin, mạng, chế độ Nguồn điện thấp, thói quen mở app.
2. Lần trước có thể ở tiến trình khác (app đã tắt); dùng chung để mỗi job chỉ được báo một lần.
3. Không chạy trên main actor; `store` là class `@MainActor` (tự `Sendable`), rồi `await` sang main actor.
4. Chạm vào kết quả thì mở bằng đúng đường của deep link (`AppRouter.open`), không cần cách đọc thứ hai.
5. Chứng minh đường xử lý (hỏi máy chủ, so lần thấy, báo, bấm banner mở job); không chứng minh lúc nào iOS đánh thức app.

</details>
