# Thông báo và deep link (Bài 9)

[← README](../README.md)

Job chạy xong thì app báo bằng banner. Bấm vào banner thì app mở thẳng chi tiết job đó, dù đang ở tab nào.

App đã đóng thì việc báo do làm mới nền đảm nhận (Bài 23): xem [Chạy nền và Spotlight](chay-nen-va-spotlight.md).

## Deep link `ciapp://`

Deep link là URL mở thẳng một màn hình trong app:

| URL | Mở |
| --- | --- |
| `ciapp://job/j-demo-107` | chi tiết job `j-demo-107` |
| `ciapp://jobs`, `ciapp://build`, `ciapp://status`, `ciapp://settings` | tab tương ứng |
| `ciapp://connect?server=ci.local` | màn Kết nối, điền sẵn địa chỉ (Bài 12, xem [Quét mã QR](quet-qr.md)) |

Bốn mảnh ghép:

1. **Đăng ký scheme**: khoá `CFBundleURLTypes` trong `Config/CIApp-Info.plist` báo cho iOS biết URL `ciapp://…` thuộc về app này.
2. **Phân tích URL**: `Packages/CIKit/Sources/CIShared/DeepLink.swift` đổi URL thành `DeepLink.job(id:)` hoặc `DeepLink.tab(_)`. Link lạ hoặc sai dạng trả về `nil`, app bỏ qua chứ không mở màn hình sai.
3. **Nhận URL**: `RootView` dùng `.onOpenURL`, SwiftUI gọi nó mỗi khi iOS mở app bằng một URL.
4. **Mở màn hình**: `AppRouter` giữ tab đang chọn và ngăn xếp màn hình của tab Job. Trước bài này mỗi View tự giữ trạng thái điều hướng; để mở được màn hình **từ ngoài vào**, trạng thái đó phải nằm ở một chỗ chung:
   - `TabView(selection: $router.selectedTab)`
   - `NavigationStack(path: $router.jobsPath)`: ngăn xếp là một mảng. Chạm vào dòng thì SwiftUI thêm phần tử; deep link gán thẳng mảng mới `[.jobID("j-demo-107")]`.
   - Từ Bài 30 mỗi cửa sổ (iPad có thể mở nhiều) có router riêng; bấm thông báo mở link ở cửa sổ đang dùng qua `IntentNavigator`. Xem [Khôi phục trạng thái và Handoff](khoi-phuc-trang-thai.md#mỗi-cửa-sổ-một-router).

Link chỉ có id, chưa có dữ liệu job, nên màn `JobLoaderView` tải job trước rồi mới hiện chi tiết. Job không còn trên máy chủ thì hiện lỗi.

Thử trên iPhone: gõ `ciapp://job/j-demo-107` vào Ghi chú rồi chạm vào (app đang ở chế độ dữ liệu mẫu).

## Thông báo khi job xong

Bật trong **Cài đặt → Thông báo → Báo khi job xong**. Lần đầu iOS hỏi quyền gửi thông báo.

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Theo dõi | `Packages/CIKit/Sources/CIFeatures/Notifications/JobWatcher.swift` | Khi app đang mở, hỏi máy chủ mỗi 5 giây. So với lần trước để tìm job vừa chuyển sang thành công, lỗi hoặc huỷ |
| Gửi | `Notifications/JobNotifier.swift` | Tạo thông báo cục bộ: tiêu đề `#111 · Thành công`, kèm deep link trong `userInfo["link"]` |
| Nhận | `JobNotificationDelegate` (cùng file) | App đang mở: vẫn hiện banner. Người dùng bấm: mở deep link |

**Thông báo cục bộ** do chính app tạo, không cần máy chủ hỗ trợ hay tài khoản Apple trả phí. Giới hạn: iOS tạm dừng app khi bạn rời app, nên vòng theo dõi cũng dừng.

Muốn được báo **cả khi app đã đóng** thì máy chủ phải gửi **push** qua APNs (Apple Push Notification service). Việc này cần tài khoản Apple Developer trả phí và chứng chỉ push. Push đi qua cùng delegate, nên chỉ cần máy chủ gửi kèm khoá `"link"`.

### Swift 6: lớp delegate không gắn actor, hai hàm `async` gắn `@MainActor`

`JobNotificationDelegate` không gắn `@MainActor` cho cả lớp: hàm đồng bộ của protocol không gắn actor, gắn cả
lớp thì không khớp được. Nhưng hai hàm `async` (`willPresent`, `didReceive`) thì **phải** gắn `@MainActor`.

Bài học từ CI (run 49422583731): app crash `SIGABRT` khi bấm thông báo sau một lúc chạy nền. Bản ghi crash
(`.ips` trong file `.xcresult` của CI) cho thấy:

1. iOS gọi bản Objective-C có completion handler. Swift tự sinh một đoạn nối: chạy hàm `async` của mình, xong
   thì gọi completion handler của UIKit.
2. Đoạn nối chạy theo cách ly của hàm (`@isolated(any)`). Hàm không gắn actor thì completion handler bị gọi trên
   luồng nền (`com.apple.root.user-initiated-qos.cooperative`).
3. UIKit chỉ cho gọi completion handler trên main thread: `-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]`
   dừng app bằng `NSAssertion`.

Gắn `@MainActor` thì cả hàm lẫn completion handler chạy trên main thread. Swift cho phép hàm `async` gắn actor
thay cho yêu cầu không gắn actor của protocol, vì bên gọi vốn đã `await`. Lỗi kiểu này không lộ ra khi biên
dịch và cũng không phải lần nào cũng xảy ra (test thông báo khi app mở vẫn xanh), chỉ test bấm thông báo sau
khi app chạy nền mới bắt được.

## Thử trên CI (Simulator)

- **Unit test** (`Packages/CIKit/Tests/CISharedTests/DeepLinkTests.swift`, chạy cả trên Windows): phân tích URL, router, logic tìm job vừa xong, và `JobWatcher` với máy chủ giả lập (job xong sau 0,3 giây).
- **UI test** (`CIAppUITests/NotificationTests.swift`):
  - `XCUIApplication.open(_:)` mở deep link y như khi người dùng chạm vào link.
  - Bật công tắc, bấm **Allow** trên hộp thoại xin quyền. Hộp thoại và banner thuộc SpringBoard (màn hình chính của iOS), không thuộc app.
  - Bắt đầu build (job demo chạy 3 giây nhờ `-fast-demo-jobs`), chờ banner, chụp ảnh 16, bấm banner, kiểm tra app mở đúng job #111.
- **Push giả lập**: sau khi test xong, CI chạy lệnh sau với file `ci/push-demo.apns`. File này có đúng dạng của push thật từ APNs. CI chụp banner trên màn hình chính thành ảnh 17.
  ```
  xcrun simctl push <simulator> io.github.dynonexsoft.ciapp ci/push-demo.apns
  ```
