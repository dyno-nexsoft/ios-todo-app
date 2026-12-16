# Chạy unit test trên Windows (không cần Mac)

Phần logic của app (Model, Networking, ViewModel, máy chủ demo) nằm trong package nội bộ
`Packages/CIKit` (Bài 21, xem [Chia module](bai-21-chia-module.md)), không cần SwiftUI hay iOS, nên
chạy được bằng `swift test` ngay trên Windows: lỗi biên dịch và test sai hiện ra sau vài giây,
không phải chờ gần một tiếng CI macOS. Giao diện, UI test và Keychain vẫn chỉ kiểm tra
được trên CI macOS.

Trên Mac, cùng lệnh `swift test --package-path Packages/CIKit` cũng chạy được (biên dịch cho macOS, không
cần Simulator). File nào dùng framework chỉ iOS có thật mà macOS chỉ có tên (ActivityKit: module có trên
macOS SDK nhưng `ActivityAttributes` bị đánh dấu unavailable) phải chặn bằng `#if canImport(…) && os(iOS)`,
`canImport` thôi thì `swift test` trên Mac báo lỗi biên dịch.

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

Ở thư mục gốc repo (`Package.swift` nằm trong `Packages/CIKit`, nên chỉ đường bằng `--package-path`):

```powershell
swift test --package-path Packages/CIKit
```

Hoặc đứng trong thư mục package thì chỉ cần `swift test`:

```powershell
cd Packages/CIKit
swift test
```

Chỉ chạy test của một module (chỉ build module đó và các module nó phụ thuộc):

```powershell
swift test --package-path Packages/CIKit --filter CIModelsTests
```

Chỉ chạy một nhóm test:

```powershell
swift test --package-path Packages/CIKit --filter BuildFormTests
```

Lần đầu tiên trên máy mất vài phút (dựng cache module của Foundation và Swift Testing, tải swift-syntax cho
macro của Bài 31); build sạch sau đó khoảng 1 phút, trong đó swift-syntax chiếm khoảng 10 giây trên máy 16 luồng,
gần 1,5 phút nếu chỉ có 4 nhân (xem [Tự viết Swift macro](bai-31-swift-macro.md#thời-gian-build)); khi chỉ sửa vài
file, cả build lẫn test xong trong khoảng 5–20 giây. Mỗi target test in một dòng kết quả, ví dụ `Test run with 349 tests in 70 suites passed`; cộng
lại cả 7 target Swift Testing là 506 test (sau Bài 33). Performance test (Bài 22, target `CIPerformanceTests`) dùng XCTest nên in
riêng dòng `Executed 5 tests` và các dòng `⏱` có số đo; chúng làm lần chạy lâu thêm khoảng 10 giây. Bỏ qua khi
chỉ cần kiểm tra nhanh:

```powershell
swift test --package-path Packages/CIKit --skip CIPerformanceTests
```

## Test nào chạy ở đâu

| File test | Windows (`swift test`) | CI macOS |
|---|---|---|
| `CISharedTests/DeepLinkTests.swift`: đọc và dựng deep link `ciapp://` | ✅ | ✅ |
| `CIModelsTests/ModelTests.swift`: ngày giờ, `JSONValue`, chữ trong log, `LogBuffer` | ✅ | ✅ |
| `CIModelsTests/CIDateFastPathTests.swift`: đường đọc ngày giờ nhanh (Bài 29) cho đúng kết quả của `ISO8601DateFormatter` (định dạng máy chủ, 21 chuỗi lạ, 3 000 chuỗi tạo theo hạt giống cố định) | ✅ | ✅ |
| `CIModelsTests/SeenFailureTests.swift`: nút "Đã xem" của widget tương tác (Bài 27): hiện đỏ/xám/không gì theo id đã xem, kho App Group, không ghi đè bản tóm tắt | ✅ | ✅ |
| `CINetworkingTests/NetworkingTests.swift`: địa chỉ máy chủ, decode JSON, dấu vân tay | ✅ | ✅ |
| `CINetworkingTests/HTTPCIClientTests.swift`: HTTPCIClient thật qua `URLProtocol` giả | ✅ | ✅ |
| `CIFeaturesTests/FeatureTests.swift`: form build, định dạng, gộp trang job, ViewModel + máy chủ demo | ✅ | ✅ |
| `CIFeaturesTests/LocaleFormatTests.swift`: định dạng theo vùng (Bài 28) với `Locale` cố định (vi_VN, en_US, fr_FR, ar_EG), lịch và múi giờ cố định: thời lượng, phần trăm, giờ lưu offline, "25 phút trước", dung lượng. So chịu được khác biệt nhỏ giữa Foundation trên Windows/Linux và Apple (xem [Bản địa hoá nâng cao](bai-28-ban-dia-hoa.md#foundation-trên-windowslinux-khác-apple-một-chút)) | ✅ | ✅ |
| `CIFeaturesTests/DeepLinkRoutingTests.swift`: deep link mở đúng tab và job (`AppRouter`), theo dõi job xong (`JobWatcher`) | ✅ | ✅ |
| `CIFeaturesTests/JobSummaryTests.swift`: bản tóm tắt job cho widget, kho App Group | ✅ | ✅ |
| `CIFeaturesTests/WidgetTests.swift`: gửi bản tóm tắt cho widget, logic App Intents | ✅ | ✅ |
| `CIAppTests/AppShellTests.swift`: giao diện sáng/tối, phiên bản app, ServerStore, Keychain, widget extension được nhúng | ❌ | ✅ |
| `CIAppTests/LocalizationTests.swift`: bản dịch tiếng Anh trong String Catalog, chọn đúng dạng số nhiều (Bài 28) | ❌ | ✅ |
| `ci/test-check-translations.py`: script kiểm tra bản dịch (Python, không phải Swift): `python ci/test-check-translations.py` | ✅ | (Linux, nếu lint.yml gọi) |
| `CIAppTests/WidgetSnapshotTests.swift`: vẽ widget thành ảnh 19, 20 bằng `ImageRenderer` (SwiftUI) | ❌ | ✅ |
| `CIFeaturesTests/TipTests.swift`: logic mục Ủng hộ tác giả (xếp gói, thông báo sau khi mua) | ✅ | ✅ |
| `CIAppTests/TipStoreKitTests.swift`: tải gói và mua với cửa hàng giả (StoreKitTest) | ❌ | ✅ |
| `CIFeaturesTests/LiveActivityTests.swift`: dữ liệu Live Activity, dismissal policy, watcher + máy chủ demo | ✅ | ✅ |
| `CIAppTests/LiveActivitySnapshotTests.swift`: vẽ Live Activity thành ảnh 23, 24 bằng `ImageRenderer` | ❌ | ✅ |
| `CIFeaturesTests/OfflineCacheTests.swift`: bộ nhớ offline (giới hạn, cắt log, khoá máy chủ), ViewModel khi mất mạng | ✅ | ✅ |
| `CIAppTests/OfflineSwiftDataTests.swift`: cùng các bài kiểm tra (`OfflineStoreContract.swift`) với bản SwiftData (container trong RAM) | ❌ | ✅ |
| `CIFeaturesTests/BuildStatsTests.swift`: số liệu biểu đồ thống kê (nhóm theo ngày, trung bình, tỉ lệ), ViewModel tải lại mỗi phút | ✅ | ✅ |
| `CIFeaturesTests/JobSearchTests.swift`: tìm kiếm không dấu, lọc theo trạng thái, ViewModel khi mất mạng, tên và nội dung file log | ✅ | ✅ |
| `CIFeaturesTests/SplitViewTests.swift`: chọn job trong split view của iPad, deep link chọn đúng job, độ rộng nội dung dễ đọc | ✅ | ✅ |
| `CIAppTests/IPadInfoPlistTests.swift`: Info.plist của app đã build khai báo iPad và 4 hướng xoay | ❌ | ✅ |
| `CIFeaturesTests/FeedbackRulesTests.swift`: khi nào rung (job của mình xong, đổi bộ lọc, kéo làm mới), mức hiệu ứng theo Giảm chuyển động và UI test | ✅ | ✅ |
| `CIFeaturesTests/BackgroundRefreshTests.swift`: "lần thấy" job, chọn job cần báo, giờ lên lịch, một lần làm mới nền với máy chủ demo, không báo trùng với vòng theo dõi lúc app mở | ✅ | ✅ |
| `CIAppTests/BackgroundInfoPlistTests.swift`: Info.plist của app đã build cho phép làm mới nền (identifier, chế độ `fetch`) | ❌ | ✅ |
| `CIFeaturesTests/SpotlightTests.swift`: Job → nội dung tìm kiếm (không có địa chỉ máy chủ), id của mục ↔ deep link, chỉ ghi job mới hoặc đã đổi | ✅ | ✅ |
| `CIAppTests/SpotlightActivityTests.swift`: đọc job từ `NSUserActivity` của kết quả Spotlight (Core Spotlight) | ❌ | ✅ |
| `CIFeaturesTests/StateRestorationTests.swift`: khôi phục trạng thái cửa sổ (Bài 30): ghi/đọc bản lưu, phiên bản, dữ liệu hỏng, máy chủ khác, job đã xoá, link thắng trạng thái cũ; `userInfo` của Handoff ↔ deep link | ✅ | ✅ |
| `CIAppTests/HandoffActivityTests.swift`: `NSUserActivity` của Handoff, chung đường với Spotlight, `NSUserActivityTypes` trong Info.plist đã build | ❌ | ✅ |
| `CIFeaturesTests/TelemetryTests.swift`: Firebase qua protocol (Bài 20): tên sự kiện Analytics, lọc dữ liệu nhạy cảm khỏi lỗi non-fatal, đếm lỗi liền nhau, cờ Remote Config với bản giả, ViewModel gửi sự kiện | ✅ | ✅ |
| `CIFeaturesTests/LogSummaryTests.swift`: tóm tắt log bằng AI (Bài 24): cắt log theo context window, instructions và prompt, chọn ngôn ngữ trả lời, bản giả, ViewModel (thử lại khi vượt context window, đổi lỗi). Mô hình thật không chạy trong test | ✅ | ✅ |
| `CIFeaturesTests/LiveLogHubTests.swift`, `ConcurrencyTests.swift`: Swift Concurrency (Bài 26): log trực tiếp (`AsyncStream`, actor dùng chung, reentrancy, dừng khi hết người nghe), TaskGroup có giới hạn số task, huỷ, debounce ô tìm trong log, tải song song tab Máy chủ; chạy bằng đồng hồ giả (`Support/ManualClock.swift`), không chờ thời gian thật | ✅ | ✅ |
| `CIFeaturesTests/AppLockTests.swift`, `ServerQRCodeTests.swift`: khoá và mở app (Face ID giả), đọc nội dung mã QR | ✅ | ✅ |
| `PrivacyManifestTests/PrivacyManifestTests.swift`: Privacy Manifest của app và widget (Bài 25): reason code và loại dữ liệu nằm trong danh sách của Apple, quét code của app và package để không sót required reason API, `ITSAppUsesNonExemptEncryption` trong Info.plist. Đọc file trong repo nên chạy được trên Windows | ✅ | ✅ |
| `CIAppTests/PrivacyManifestBundleTests.swift`: Privacy Manifest nằm đúng trong CIApp.app và CIAppWidget.appex đã build, Info.plist đã build có khoá mã hoá | ❌ | ✅ |
| `CIAppTests/QRImageReaderTests.swift`: đọc mã QR từ ảnh (Vision) | ❌ | ✅ |
| `CIMacrosTests/URLMacroTests.swift`: macro `#URL` (Bài 31): code sinh ra, từng lỗi biên dịch (dòng, cột, mã, câu chữ), đề xuất sửa, gọi `#URL` thật qua tiến trình plugin. Không có trong scheme Xcode: target macro chỉ build cho máy build, không cho Simulator | ✅ | ❌ (job Lint trên Linux chạy) |
| `CISnapshotTests/`: bộ so ảnh của snapshot test (Bài 22): đọc/ghi PNG (file do zlib thật tạo), giải nén DEFLATE, CRC-32, Adler-32, đếm pixel khác và ngưỡng, quy trình ảnh mẫu (ghi lần đầu, ghi lại, báo đỏ) trong thư mục tạm | ✅ | ✅ |
| `CIPerformanceTests/HotPathPerformanceTests.swift`: thời gian lọc 10 000 job, thống kê 5 000 job, đọc JSON 5 000 job, đọc 10 000 chuỗi thời gian (Bài 29), cắt log 50 000 dòng; ngưỡng thô (XCTest). Trên Apple thêm `measure(metrics:)` | ✅ | ✅ |
| `CIAppTests/ComponentSnapshotTests.swift`: vẽ dòng job, icon trạng thái, widget, widget tương tác (Bài 27), Live Activity, mục Thống kê (sáng + tối) bằng `ImageRenderer` và so với ảnh mẫu trong `CIAppTests/__Snapshots__/` | ❌ | ✅ |
| `CIAppUITests/`: UI test, kiểm tra trợ năng, ảnh chụp màn hình | ❌ | ✅ |

Đường dẫn `CISharedTests/…`, `CIFeaturesTests/…` nằm trong `Packages/CIKit/Tests/`. Trên CI macOS, scheme
`CIApp` chạy chúng trên iPhone Simulator cùng với `CIAppTests` và UI test.

Vì sao một số chỉ chạy trên macOS: chúng cần thứ chỉ có trên nền tảng Apple, gồm SwiftUI/UIKit,
Keychain (module `Security`), Info.plist và String Catalog được build vào app, StoreKit, SwiftData, Charts,
CoreTransferable, BackgroundTasks, Core Spotlight, Firebase, Foundation Models, cùng `LocalizedStringResource`. Simulator iOS cũng chỉ có trên macOS.

## Package.swift hoạt động thế nào

- `Packages/CIKit/Package.swift` khai báo 5 module của app (`CIShared`, `CIModels`, `CINetworking`, `CIFeatures`,
  `CIWidgetUI`), module `CISnapshot` chỉ test dùng (Bài 22), macro `#URL` (Bài 31: `CIMacros` và target macro
  `CIMacrosPlugin`, phụ thuộc swift-syntax ghim trong `Package.resolved`), và 8 target test. Macro chạy được
  trên Windows: SwiftPM build `CIMacrosPlugin` thành chương trình `.exe` và trình biên dịch gọi nó khi gặp `#URL`. Mỗi module lấy mọi file trong `Sources/<tên module>/`, không cần liệt kê
  từng file. App, widget và UI test trong Xcode dùng chính các module này (`project.yml`, mục `packages:`).
- Vài thứ Windows/Linux không có được thay ngay trong module, bằng `#if canImport(...)`:
  `TrustDelegate` rút gọn khi không có Security/CryptoKit (không kiểm tra chứng chỉ HTTPS),
  `String(localized:)` trả nguyên câu tiếng Việt khi không phải nền tảng Apple (`CIShared/StringLocalized.swift`),
  `FoundationNetworking` (trên Linux và Windows, `URLSession` nằm ở module riêng này) được `CINetworking`
  import sẵn cho module dùng nó, và `CIWidgetUI` (SwiftUI) biên dịch thành rỗng.
- File cần framework chỉ có trên Apple (SwiftUI cho màn hình của app, Security cho Keychain, SwiftData,
  StoreKit, Firebase, Foundation Models, BackgroundTasks, Core Spotlight, `LocalizedStringResource`…) nằm ở
  target app `CIApp/`, không nằm trong package. Vì vậy phần logic của các tính năng được tách khỏi file giao
  diện: ví dụ `LogViewModel.swift` (module `CIFeatures`) và `LogView.swift` (app), `BuildStats.swift` và
  `BuildStatsSection.swift`, `LogExport.swift` và `LogExport+Transferable.swift`, `Telemetry.swift` và
  `FirebaseTelemetry.swift`, `LogSummary.swift` và `FoundationModelsLogSummarizer.swift`.

Thêm file Swift mới: file logic (chỉ dùng Foundation/Observation) đặt vào module hợp lý trong
`Packages/CIKit/Sources/`, file dùng SwiftUI/UIKit/Security đặt vào `CIApp/` (bảng đầy đủ ở
[Chia module](bai-21-chia-module.md#thêm-file-mới-vào-đâu)). File test mới trong `Packages/CIKit/Tests/<Module>Tests/` tự động
chạy trên Windows; test cần app đã build hay API chỉ có trên Apple thì đặt vào `CIAppTests/`.
