# Chạy unit test trên Windows (không cần Mac)

Phần logic của app (Model, Networking, ViewModel, máy chủ demo) không cần SwiftUI hay iOS, nên
chạy được bằng `swift test` ngay trên Windows: lỗi biên dịch và test sai hiện ra sau vài giây,
không phải chờ 10–15 phút CI macOS. Giao diện, UI test, Keychain và bản dịch vẫn chỉ kiểm tra
được trên CI macOS.

## Cài đặt (một lần)

1. **Visual Studio** (bản Community là đủ), chọn workload *Desktop development with C++*
   (cần MSVC và Windows SDK để Swift liên kết chương trình).
2. **Swift cho Windows**: tải bộ cài ở <https://www.swift.org/install/windows/> hoặc
   ```powershell
   winget install --id Swift.Toolchain -e
   ```
3. **Mở terminal mới** (bộ cài thêm `SDKROOT` và `Path`; terminal cũ chưa thấy). Kiểm tra:
   ```powershell
   swift --version
   ```

Nếu `swift` báo `could not find CLI tool 'link'` hoặc `unable to load standard library`, terminal
chưa có biến `SDKROOT`: đóng hẳn rồi mở lại terminal (hoặc ứng dụng chứa terminal, như VS Code).

## Lệnh chạy

Ở thư mục gốc repo (nơi có `Package.swift`):

```powershell
swift test
```

Chỉ chạy một nhóm test:

```powershell
swift test --filter BuildFormTests
```

Lần đầu tiên trên máy mất vài phút (dựng cache module của Foundation và Swift Testing); build
sạch sau đó khoảng 30–40 giây; khi chỉ sửa vài file, cả build lẫn test xong trong khoảng 5–20 giây.
Kết quả nằm ở dòng cuối, ví dụ `Test run with 49 tests in 12 suites passed`.

## Test nào chạy ở đâu

| File test | Windows (`swift test`) | CI macOS |
|---|---|---|
| `NetworkingTests.swift`: địa chỉ máy chủ, ngày giờ, decode JSON, log, dấu vân tay | ✅ | ✅ |
| `HTTPCIClientTests.swift`: HTTPCIClient thật qua `URLProtocol` giả | ✅ | ✅ |
| `FeatureTests.swift`: form build, định dạng, gộp trang job, ViewModel + máy chủ demo | ✅ | ✅ |
| `WidgetTests.swift`: bản tóm tắt job cho widget, kho App Group, logic App Intents | ✅ | ✅ |
| `AppShellTests.swift`: giao diện sáng/tối, phiên bản app, ServerStore, Keychain, widget extension được nhúng | ❌ | ✅ |
| `LocalizationTests.swift`: bản dịch tiếng Anh trong String Catalog | ❌ | ✅ |
| `WidgetSnapshotTests.swift`: vẽ widget thành ảnh 19, 20 bằng `ImageRenderer` (SwiftUI) | ❌ | ✅ |
| `TipTests.swift`: logic mục Ủng hộ tác giả (xếp gói, thông báo sau khi mua) | ✅ | ✅ |
| `TipStoreKitTests.swift`: tải gói và mua với cửa hàng giả (StoreKitTest) | ❌ | ✅ |
| `LiveActivityTests.swift`: dữ liệu Live Activity, dismissal policy, watcher + máy chủ demo | ✅ | ✅ |
| `LiveActivitySnapshotTests.swift`: vẽ Live Activity thành ảnh 23, 24 bằng `ImageRenderer` | ❌ | ✅ |
| `OfflineCacheTests.swift`: bộ nhớ offline (giới hạn, cắt log, khoá máy chủ), ViewModel khi mất mạng | ✅ | ✅ |
| `OfflineSwiftDataTests.swift`: cùng các bài kiểm tra với bản SwiftData (container trong RAM) | ❌ | ✅ |
| `BuildStatsTests.swift`: số liệu biểu đồ thống kê (nhóm theo ngày, trung bình, tỉ lệ), ViewModel tải lại mỗi phút | ✅ | ✅ |
| `JobSearchTests.swift`: tìm kiếm không dấu, lọc theo trạng thái, ViewModel khi mất mạng, tên và nội dung file log | ✅ | ✅ |
| `SplitViewTests.swift`: chọn job trong split view của iPad, deep link chọn đúng job, độ rộng nội dung dễ đọc | ✅ | ✅ |
| `IPadInfoPlistTests.swift`: Info.plist của app đã build khai báo iPad và 4 hướng xoay | ❌ | ✅ |
| `FeedbackRulesTests.swift`: khi nào rung (job của mình xong, đổi bộ lọc, kéo làm mới), mức hiệu ứng theo Giảm chuyển động và UI test | ✅ | ✅ |
| `BackgroundRefreshTests.swift`: "lần thấy" job, chọn job cần báo, giờ lên lịch, một lần làm mới nền với máy chủ demo, không báo trùng với vòng theo dõi lúc app mở | ✅ | ✅ |
| `BackgroundInfoPlistTests.swift`: Info.plist của app đã build cho phép làm mới nền (identifier, chế độ `fetch`) | ❌ | ✅ |
| `SpotlightTests.swift`: Job → nội dung tìm kiếm (không có địa chỉ máy chủ), id của mục ↔ deep link, chỉ ghi job mới hoặc đã đổi | ✅ | ✅ |
| `SpotlightActivityTests.swift`: đọc job từ `NSUserActivity` của kết quả Spotlight (Core Spotlight) | ❌ | ✅ |
| `TelemetryTests.swift`: Firebase qua protocol (Bài 20): tên sự kiện Analytics, lọc dữ liệu nhạy cảm khỏi lỗi non-fatal, đếm lỗi liền nhau, cờ Remote Config với bản giả, ViewModel gửi sự kiện | ✅ | ✅ |
| `LogSummaryTests.swift`: tóm tắt log bằng AI (Bài 24): cắt log theo context window, instructions và prompt, chọn ngôn ngữ trả lời, bản giả, ViewModel (thử lại khi vượt context window, đổi lỗi). Mô hình thật không chạy trong test | ✅ | ✅ |
| `PrivacyManifestTests.swift`: Privacy Manifest của app và widget (Bài 25): reason code và loại dữ liệu nằm trong danh sách của Apple, quét code để không sót required reason API, `ITSAppUsesNonExemptEncryption` trong Info.plist. Đọc file trong repo nên chạy được trên Windows | ✅ | ✅ |
| `PrivacyManifestBundleTests.swift`: Privacy Manifest nằm đúng trong CIApp.app và CIAppWidget.appex đã build, Info.plist đã build có khoá mã hoá | ❌ | ✅ |
| `CIAppUITests/`: UI test, kiểm tra trợ năng, ảnh chụp màn hình | ❌ | ✅ |

Vì sao một số chỉ chạy trên macOS: chúng cần thứ chỉ có trên nền tảng Apple, gồm SwiftUI/UIKit,
Keychain (module `Security`), Info.plist và String Catalog được build vào app, StoreKit, SwiftData, Charts,
CoreTransferable, BackgroundTasks, Core Spotlight, Firebase, Foundation Models, cùng `LocalizedStringResource`. Simulator iOS cũng chỉ có trên macOS.

## Package.swift hoạt động thế nào

- `Package.swift` liệt kê từng file logic trong `CIApp/` (không di chuyển file nào). Target Xcode
  vẫn lấy nguồn theo thư mục trong `project.yml`, không đọc `Package.swift`.
- `SwiftPMShims/` chứa bản thay thế cho những thứ Windows không có, chỉ dùng khi chạy `swift test`:
  `TrustDelegate` rút gọn (không kiểm tra chứng chỉ HTTPS), `String(localized:)` trả nguyên câu
  tiếng Việt, và `FoundationNetworking` (trên Windows, `URLSession` nằm ở module riêng này).
- Vài phần logic đã được tách khỏi file giao diện để biên dịch được trên Windows:
  `LogViewModel.swift`, `StatusViewModel.swift`, `JobFormat.swift`, `JobState+Title.swift`,
  `TrustDelegate+Fingerprint.swift`, `BuildStats.swift` (số liệu của biểu đồ, Bài 16), `JobSearch.swift`
  (tìm kiếm, tách khỏi `JobsView`), `LogExport.swift` (phần `Transferable` nằm riêng ở
  `LogExport+Transferable.swift`), `ReadableWidth.swift` (lề của nội dung trên iPad, phần SwiftUI nằm ở
  `DesignSystem/Components/ReadableContentWidth.swift`) và `FeedbackRules.swift` (khi nào rung, mức hiệu
  ứng, Bài 19; phần SwiftUI nằm riêng ở `Feedback+SwiftUI.swift`). Logic chọn job của split view (Bài 18)
  nằm trong `AppRouter.swift`. Bài 23 viết sẵn theo cách này: `BackgroundRefresh.swift`, `SeenJobs.swift`,
  `JobSpotlight.swift` là logic; `AppRefresh.swift` (BackgroundTasks) và `CoreSpotlightIndex.swift` nằm trong `exclude`.
  Firebase (Bài 20): `Telemetry.swift` và `FeatureFlags.swift` (protocol,
  logic) chạy trên Windows; `FirebaseTelemetry.swift` (gọi Firebase) và `Telemetry+Environment.swift`
  (SwiftUI) nằm trong `exclude`.
  Bài 24 cũng vậy: `LogSummary.swift`, `LogSummaryViewModel.swift`, `FakeLogSummarizer.swift` là logic;
  `FoundationModelsLogSummarizer.swift` (Foundation Models) và `AISummarySection.swift` (SwiftUI) nằm trong `exclude`.

Thêm file Swift mới vào `CIApp/`: `swift build` sẽ cảnh báo file chưa được xếp loại. File logic
(chỉ dùng Foundation/Observation) thêm vào `sources`, file dùng SwiftUI/UIKit/Security thêm vào
`exclude`. File test mới trong `CIAppTests/` tự động chạy trên Windows; nếu nó cần API chỉ có trên
Apple, thêm tên file vào `exclude` của target `CIAppTests`.
