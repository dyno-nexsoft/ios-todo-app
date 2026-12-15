# Bài 9: Thông báo và deep link

[← Bài 8](bai-08-app-ci-rest-api.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 10 →](bai-10-khoa-app-face-id.md)

Job chạy xong thì app báo bằng banner. Bấm vào banner thì app mở thẳng chi tiết job đó, dù đang ở tab nào.

Không có thông báo thì phải mở app liên tục để biết build xong chưa. Không có deep link thì bấm thông báo chỉ mở app ở màn hình cũ, người dùng phải tự tìm job. Bài này học hai thứ đi cùng nhau: **deep link** (URL mở thẳng một màn hình, dùng lại ở widget, Siri, mã QR, Live Activity) và **thông báo cục bộ** (app tự báo, không cần máy chủ).

App đã đóng thì việc báo do làm mới nền đảm nhận (Bài 23): xem [Chạy nền và Spotlight](bai-23-chay-nen-va-spotlight.md).

## Deep link `ciapp://`

Deep link là URL mở thẳng một màn hình trong app:

| URL | Mở |
| --- | --- |
| `ciapp://job/j-demo-107` | chi tiết job `j-demo-107` |
| `ciapp://jobs`, `ciapp://build`, `ciapp://status`, `ciapp://settings` | tab tương ứng |
| `ciapp://connect?server=ci.local` | màn Kết nối, điền sẵn địa chỉ (Bài 12, xem [Quét mã QR](bai-12-quet-qr.md)) |

Bốn mảnh ghép:

1. **Đăng ký scheme**: khoá `CFBundleURLTypes` trong `Config/CIApp-Info.plist` báo cho iOS biết URL `ciapp://…` thuộc về app này.
2. **Phân tích URL**: `Packages/CIKit/Sources/CIShared/DeepLink.swift` đổi URL thành `DeepLink.job(id:)` hoặc `DeepLink.tab(_)`. Link lạ hoặc sai dạng trả về `nil`, app bỏ qua chứ không mở màn hình sai.
3. **Nhận URL**: `RootView` dùng `.onOpenURL`, SwiftUI gọi nó mỗi khi iOS mở app bằng một URL.
4. **Mở màn hình**: `AppRouter` giữ tab đang chọn và ngăn xếp màn hình của tab Job. Trước bài này mỗi View tự giữ trạng thái điều hướng; để mở được màn hình **từ ngoài vào**, trạng thái đó phải nằm ở một chỗ chung:
   - `TabView(selection: $router.selectedTab)`
   - `NavigationStack(path: $router.jobsPath)`: ngăn xếp là một mảng. Chạm vào dòng thì SwiftUI thêm phần tử; deep link gán thẳng mảng mới `[.jobID("j-demo-107")]`.
   - Từ Bài 30 mỗi cửa sổ (iPad có thể mở nhiều) có router riêng; bấm thông báo mở link ở cửa sổ đang dùng qua `IntentNavigator`. Xem [Khôi phục trạng thái và Handoff](bai-30-khoi-phuc-trang-thai.md#mỗi-cửa-sổ-một-router).

Link chỉ có id, chưa có dữ liệu job, nên màn `JobLoaderView` tải job trước rồi mới hiện chi tiết. Job không còn trên máy chủ thì hiện lỗi.

Thử trên iPhone: gõ `ciapp://job/j-demo-107` vào Ghi chú rồi chạm vào (app đang ở chế độ dữ liệu mẫu).

## Thông báo khi job xong

Bật trong **Cài đặt → Thông báo → Báo khi job xong**. Lần đầu iOS hỏi quyền gửi thông báo.

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Theo dõi | `Packages/CIKit/Sources/CIFeatures/Notifications/JobWatcher.swift` | Khi app đang mở, hỏi máy chủ mỗi 5 giây. So với lần trước để tìm job vừa chuyển sang thành công, lỗi hoặc huỷ |
| Gửi | `CIApp/Notifications/JobNotifier.swift` | Tạo thông báo cục bộ: tiêu đề `#111 · Thành công`, kèm deep link trong `userInfo["link"]` |
| Nhận | `JobNotificationDelegate` (cùng file) | App đang mở: vẫn hiện banner. Người dùng bấm: mở deep link |

**Thông báo cục bộ** do chính app tạo, không cần máy chủ hỗ trợ hay tài khoản Apple trả phí. Giới hạn: iOS tạm dừng app khi bạn rời app, nên vòng theo dõi cũng dừng.

Muốn được báo **cả khi app đã đóng** thì máy chủ phải gửi **push** qua APNs (Apple Push Notification service). Việc này cần tài khoản Apple Developer trả phí và chứng chỉ push. Push đi qua cùng delegate, nên chỉ cần máy chủ gửi kèm khoá `"link"`.

### Swift 6: delegate dùng bản completion handler, làm việc trên main actor

`JobNotificationDelegate` không gắn actor và dùng bản **completion handler** của `willPresent`/`didReceive`
thay cho bản `async`. Bài học từ CI:

1. **Bản `async` không gắn actor làm app crash** (run 49422583731, `SIGABRT`, thấy trong bản ghi `.ips` của file
   `.xcresult`). iOS gọi bản Objective-C; Swift tự sinh đoạn nối chạy hàm `async` rồi gọi completion handler của
   UIKit ngay trên luồng nền (`com.apple.root.user-initiated-qos.cooperative`). UIKit chỉ cho gọi trên main
   thread: `-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]` dừng app bằng `NSAssertion`. Lỗi
   không lộ ra khi biên dịch và không phải lần nào cũng xảy ra: test thông báo lúc app mở vẫn xanh, chỉ test bấm
   thông báo sau khi app chạy nền mới bắt được.
2. **Gắn `@MainActor` cho bản `async` thì không biên dịch** (run 49436006631): `UNNotificationResponse`,
   `UNNotification`, `UNUserNotificationCenter` không phải `Sendable`, không được chuyển sang main actor
   (`@preconcurrency import` cũng không gỡ được).
3. **Cách đang dùng:** ngay trong hàm, đọc chuỗi link (kiểu `Sendable`) ra khỏi `UNNotificationResponse`; rồi
   `Task { @MainActor in ... }` mở link và gọi completion handler. SDK khai báo completion handler là
   `@escaping @Sendable`, nên mang sang main actor được.

## Thử trên CI (Simulator)

- **Unit test, chạy cả trên Windows**:
  - `Packages/CIKit/Tests/CISharedTests/DeepLinkTests.swift`: phân tích URL (`parsesJobLink`, `rejectsInvalidLinks`, `roundTrips`…).
  - `Packages/CIKit/Tests/CIFeaturesTests/DeepLinkRoutingTests.swift`: router (`AppRouterTests`), logic tìm job vừa xong (`JobWatchTests`), và `JobWatcher` với máy chủ giả lập, job xong sau 0,3 giây (`notifiesWhenBuildFinishes`).
- **UI test** (`CIAppUITests/NotificationTests.swift`, file có hai class):
  - `DeepLinkTests`: `XCUIApplication.open(_:)` mở deep link y như khi người dùng chạm vào link (`testDeepLinkOpensTabAndJob`); job không còn thì hiện lỗi (`testDeepLinkToMissingJobShowsError`).
  - `NotificationTests.testNotificationWhenJobFinishesOpensJob`:
    - Bật công tắc, bấm **Allow** trên hộp thoại xin quyền. Hộp thoại và banner thuộc SpringBoard (màn hình chính của iOS), không thuộc app.
    - Bắt đầu build (job demo chạy 3 giây nhờ `-fast-demo-jobs`), chờ banner, chụp ảnh `16-thong-bao.png`, bấm banner, kiểm tra app mở đúng job #111.
- **Push giả lập**: sau khi test xong, CI (bước "Thử push giả lập" trong `.github/workflows/ci.yml`) chạy lệnh sau với file `ci/push-demo.apns`. File này có đúng dạng của push thật từ APNs. CI chụp banner trên màn hình chính thành ảnh `17-push-simctl.png`.
  ```
  xcrun simctl push <simulator> io.github.dynonexsoft.ciapp ci/push-demo.apns
  ```

## Giới hạn

| Việc | Windows | CI (Simulator) | Cần thêm |
| --- | :---: | :---: | --- |
| Phân tích deep link, router, `JobWatcher` | `swift test` | có | |
| Banner thông báo cục bộ, bấm banner mở job | | UI test, ảnh 16 | |
| Push từ máy chủ thật qua APNs | | chỉ giả lập bằng `simctl push`, ảnh 17 | tài khoản Apple Developer trả phí, chứng chỉ push, máy chủ gửi push |
| Báo khi app đã đóng hẳn | | | push (như trên), hoặc làm mới nền của Bài 23 (iOS tự chọn lúc chạy) |
| Chạm link `ciapp://` trong Ghi chú, Safari | | | iPhone thật (cài bằng Sideloadly) hoặc Simulator trên Mac |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [DeepLink.swift](../Packages/CIKit/Sources/CIShared/DeepLink.swift): `init?(url:)` trả `nil` với link lạ; `url` dựng ngược lại link.
2. [AppRouter.swift](../Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift): `open(_:)` đổi tab và gán thẳng mảng `jobsPath`.
3. [RootView.swift](../CIApp/App/RootView.swift): `.onOpenURL`, nơi URL từ iOS đi vào app.
4. [JobWatcher.swift](../Packages/CIKit/Sources/CIFeatures/Notifications/JobWatcher.swift): `JobWatch.newlyFinished` so hai lần hỏi máy chủ; `run()` lặp tới khi Task bị huỷ.
5. [JobNotifier.swift](../CIApp/Notifications/JobNotifier.swift): `jobFinished` gắn link vào `userInfo`; `JobNotificationDelegate` đọc link rồi mới sang main actor.
6. [NotificationTests.swift](../CIAppUITests/NotificationTests.swift): cách tìm banner trong SpringBoard và chụp ảnh 16.

**Bài tập:**

1. Phá để xem test bắt: trong `DeepLink.init?(url:)`, nhánh `host == "job"`, bỏ điều kiện `parts.count == 1`. Chạy `swift test --package-path Packages/CIKit --filter DeepLinkTests`.
   Gợi ý: xem tham số nào của `rejectsInvalidLinks` đỏ, và vì sao `ciapp://job/a/b` không nên mở job `a`.
2. Phá logic theo dõi: trong `JobWatch.newlyFinished(previous:current:)`, bỏ `.filter { !$0.state.isFinished }`. Chạy `swift test --package-path Packages/CIKit --filter JobWatchTests`.
   Gợi ý: job `c` đã lỗi từ trước; người dùng có muốn bị báo lại mỗi 5 giây không?
3. Mở rộng: hiện link tab bỏ qua query (`ciapp://settings?x=1` vẫn mở Cài đặt). Làm cho link tab có query bị từ chối: thêm `"ciapp://settings?x=1"` vào `rejectsInvalidLinks` trong `DeepLinkTests.swift` (test đỏ), rồi sửa nhánh `else` (link tab) của `init?(url:)` cho test xanh lại.
   Gợi ý: `url.query` là `nil` khi link không có query. Đừng đụng nhánh `connect`, nó cần query `server=`.
4. Đổi tiêu đề thông báo: trong `JobNotifier.title(for:)` đổi dấu `·` thành `-`. Push nhánh, xem ảnh `16-thong-bao` trong PR, và `testNotificationWhenJobFinishesOpensJob` còn xanh không.
   Gợi ý: test tìm banner bằng `label CONTAINS "#111"`, không so cả tiêu đề.

**Tự kiểm tra:**

1. Bốn mảnh ghép để `ciapp://job/j-demo-107` mở được chi tiết job là gì, mỗi mảnh nằm ở file nào?
2. Vì sao trạng thái điều hướng (`selectedTab`, `jobsPath`) phải nằm trong `AppRouter` chứ không trong từng View?
3. Thông báo cục bộ và push khác nhau thế nào? Cái nào cần tài khoản Apple trả phí?
4. Vì sao `JobNotificationDelegate` dùng bản completion handler thay cho bản `async` của `didReceive`?
5. Lần hỏi máy chủ đầu tiên của `JobWatcher` có gửi thông báo không? Vì sao?

<details>
<summary>Gợi ý trả lời</summary>

1. `CFBundleURLTypes` trong Info.plist; `DeepLink` phân tích URL; `.onOpenURL` trong `RootView`; `AppRouter` đổi tab và ngăn xếp.
2. Để code ở ngoài View (deep link, thông báo, intent) đổi được màn hình đang hiện.
3. Cục bộ do app tự tạo, không cần tài khoản; push do máy chủ gửi qua APNs, cần tài khoản trả phí.
4. Bản `async` không gắn actor gọi completion handler của UIKit trên luồng nền và làm app crash; gắn `@MainActor` thì không biên dịch vì các kiểu `UN…` không `Sendable`.
5. Không: lần đầu chỉ ghi nhận trang job (`previous == nil`), các job mẫu đã xong từ trước.

</details>
