# Kiến trúc

[← README](../README.md)

```
View (SwiftUI)  ──►  ViewModel (@Observable)  ──►  any CIAPI (protocol)
                                                     ├─ HTTPCIClient   máy chủ thật (URLSession + async/await)
                                                     └─ DemoCIServer   máy chủ giả lập (actor), dùng cho demo, UI test, Preview
                                              ──►  OfflineCache → any OfflineStore (protocol)
                                                     ├─ SwiftDataOfflineStore  lưu xuống máy (SwiftData)
                                                     └─ InMemoryOfflineStore   chỉ trong RAM: unit test, Preview
```

- **Module (Bài 21)**: phần không phụ thuộc giao diện nằm trong package nội bộ `Packages/CIKit`, chia thành 5 module: `CIShared` (tên gọi dùng chung với UI test) ← `CIModels` (dữ liệu) ← `CINetworking` (máy chủ) ← `CIFeatures` (ViewModel, logic), và `CIWidgetUI` (giao diện widget) dựa trên `CIModels`. Module ở dưới không biết module ở trên; app chỉ thấy phần `public`. Target app giữ View SwiftUI và code gọi framework chỉ có trên Apple. Xem [Chia module](bai-21-chia-module.md).
- **Macro (Bài 31)**: `#URL("…")` (module `CIMacros`) kiểm tra URL viết sẵn lúc biên dịch và trả `URL` không optional, thay `URL(string: "…")!`. Phần cài đặt là target macro `CIMacrosPlugin` (swift-syntax) chạy trên máy build, không có trong app; `CIShared` dùng nó nên mọi target build nó mà không sửa `project.yml`. Lệnh `xcodebuild` trên CI và fastlane cần `-skipMacroValidation`. Xem [Tự viết Swift macro](bai-31-swift-macro.md).
- **MVVM**: View chỉ hiển thị; dữ liệu và logic tải trang, gộp trang, polling log nằm trong ViewModel.
- **Dependency Injection**: ViewModel nhận `any CIAPI` qua `init`. Unit test truyền máy chủ giả vào, không cần mạng. Khoá app cũng vậy: `AppLock` nhận `any AppAuthenticating`, app truyền Face ID thật (`BiometricAuthenticator`), UI test và unit test truyền Face ID giả (`FakeAuthenticator`).
- **App và widget**: widget extension là một chương trình riêng, không gọi máy chủ. App ghi bản tóm tắt job vào **App Group** (vùng dữ liệu chung), widget đọc ra. Xem [Widget và App Intents](bai-11-widget-va-app-intents.md).
- **Widget tương tác và control (Bài 27)**: nút "Đã xem" trên widget chạy App Intent **trong tiến trình của widget**: ghi id job lỗi vào App Group (khoá riêng, không đụng bản tóm tắt app ghi), rồi iOS vẽ lại widget. Control trong Trung tâm điều khiển (iOS 18) chạy intent có `openAppWhenRun` **trong tiến trình của app**. Intent của cả hai biên dịch vào cả app lẫn widget; phần chỉ app có nằm trong `#if !WIDGET_EXTENSION`. Quyết định hiện gì và kho App Group là logic thuần trong `CIModels` (`SeenFailure.swift`). Xem [Widget tương tác và Trung tâm điều khiển](bai-27-widget-tuong-tac.md).
- **Lưu offline**: ViewModel nhận `OfflineCache` (bộ nhớ của máy chủ đang kết nối) giống như nhận `any CIAPI`. View không gọi SwiftData; model `@Model` chỉ dùng trên main actor trong `SwiftDataOfflineStore` rồi đổi sang struct `Job` khi trả ra. Xem [Xem offline bằng SwiftData](bai-15-swiftdata-offline.md).
- **Biểu đồ**: số liệu thống kê (nhóm theo ngày, trung bình, tỉ lệ) tính trong struct thuần `BuildStats`, View chỉ vẽ bằng Swift Charts. Xem [Biểu đồ bằng Swift Charts](bai-16-swift-charts.md).
- **Tìm kiếm và lọc**: ViewModel giữ chữ tìm kiếm và bộ lọc, `visibleJobs` lọc danh sách đã tải bằng hàm thuần `JobSearch.filter` (không import SwiftUI, test được trên Windows). Tên dễ đọc của job được dịch bằng `LocalizedStringResource` nên View truyền vào ViewModel dưới dạng closure. Chia sẻ log: `LogExport` (thuần) + `LogExport+Transferable` (CoreTransferable). Xem [Tìm kiếm, lọc và chia sẻ](bai-17-tim-kiem-va-chia-se.md).
- **iPhone và iPad**: tab Job dùng `NavigationStack` khi màn hình hẹp và `NavigationSplitView` khi rộng (`horizontalSizeClass`). Cả hai đọc và ghi cùng `AppRouter.jobsPath`; job đang chọn ở cột trái là `AppRouter.selectedJobID`, chạm vào dòng gọi `AppRouter.selectJob` (logic thuần, test được trên Windows). Deep link, thông báo, Live Activity không cần biết đang ở kiểu nào. Xem [Giao diện iPad](bai-18-ipad.md).
- **Animation và haptics**: quy tắc "khi nào rung" (`HapticRules`) và mức hiệu ứng (`MotionLevel`: đầy đủ, chỉ mờ khi Giảm chuyển động, tắt trong UI test) là code thuần, test được trên Windows. View chỉ đổi kết quả sang `SensoryFeedback`, `Animation`, `ContentTransition`. ViewModel không gọi `withAnimation`: View gắn `.animation(_:value:)` theo giá trị ViewModel đổi. Xem [Animation và haptics](bai-19-animation-va-haptics.md).
- **Chạy nền và Spotlight**: logic so sánh "lần thấy" cũ và mới (`SeenJobs`), chọn job cần báo, giờ lên lịch, đổi Job thành nội dung tìm kiếm (`JobSpotlight`) là code thuần, test được trên Windows. Chỉ `AppRefresh` (BackgroundTasks, UIKit) và `CoreSpotlightIndex` (Core Spotlight) gọi iOS. Vòng theo dõi lúc app mở (`JobWatcher`) và lần chạy nền (`BackgroundRefresher`) dùng chung một "lần thấy" lưu trên máy, nên không job nào bị báo hai lần. Kết quả Spotlight mở job qua cùng `AppRouter.open` với deep link. Xem [Chạy nền và Spotlight](bai-23-chay-nen-va-spotlight.md).
- **Cửa sổ, khôi phục trạng thái và Handoff (Bài 30)**: mỗi cửa sổ (scene) có `AppRouter` riêng, tạo trong `SceneRoot`; máy chủ, khoá Face ID… vẫn dùng chung cho cả app. Cửa sổ lưu tab, id các job đang mở (`SceneState`, JSON có số phiên bản) và chữ tìm kiếm vào `@SceneStorage`; iOS trả lại khi chính nó đã tắt app ở nền. Đọc, kiểm tra bản lưu (hỏng, phiên bản lạ, máy chủ khác, job đã xoá) và `userInfo` của Handoff là code thuần trong `CIFeatures/Restoration`, test được trên Windows. Link không đi qua View (thông báo, App Intent) đi qua `IntentNavigator` tới router của cửa sổ đang dùng. Handoff và Spotlight vào app qua cùng `JobActivity.deepLink` → `AppRouter.open`; link luôn thắng trạng thái đã lưu. Xem [Khôi phục trạng thái và Handoff](bai-30-khoi-phuc-trang-thai.md).
- **Firebase (Crashlytics, Analytics, Remote Config)**: ViewModel nhận `Telemetry` (gồm `any AnalyticsTracking` và `any CrashReporting`) qua `init`, View đọc nó và các cờ Remote Config từ Environment. Protocol, giá trị mặc định của cờ, cách lọc dữ liệu nhạy cảm khỏi lỗi nằm trong file thuần (test được trên Windows); chỉ `FirebaseTelemetry.swift` import Firebase. Thiếu file cấu hình, đang UI test hay unit test thì dùng bản không làm gì. Xem [Firebase](bai-20-firebase.md).
- **AI trên máy**: `LogSummaryViewModel` nhận `any LogSummarizing` giống như nhận `any CIAPI`: bản thật `FoundationModelsLogSummarizer` (Foundation Models, chỉ iOS 26, file riêng không import SwiftUI), bản giả `FakeLogSummarizer` cho UI test và Preview, `UnsupportedLogSummarizer` cho iOS cũ. Cắt log theo context window (`LogExcerpt`), dựng instructions và prompt (`LogSummaryPrompt`), chọn ngôn ngữ trả lời là code thuần, test được trên Windows. Mô hình chạy trên máy, log không được gửi đi đâu. Xem [Tóm tắt log lỗi bằng AI trên máy](bai-24-ai-tren-may.md).
- **Snapshot test và performance test (Bài 22)**: phần so ảnh (đọc/ghi PNG, giải nén DEFLATE, đếm pixel khác, quyết định ghi ảnh mẫu hay báo đỏ) là module thuần `CISnapshot` trong package, chỉ test dùng, có unit test chạy trên Windows. Chỉ bước vẽ view thành ảnh (`ImageRenderer`, `CGContext`) nằm ở `CIAppTests/ViewSnapshot.swift`. Ảnh mẫu ở `CIAppTests/__Snapshots__/`. Performance test đo các hàm thuần (`JobSearch`, `BuildStats`, `CIDate`, `LogExcerpt`) trong target test riêng `CIPerformanceTests`. Xem [Snapshot test và performance test](bai-22-snapshot-va-hieu-nang.md).
- **Swift Concurrency (Bài 26)**: log của job đang chạy đến qua `AsyncStream` từ `LiveLogHub`, một `actor` dùng chung của máy chủ đang kết nối (`ServerStore.liveLogs`): mỗi job một vòng hỏi máy chủ dù nhiều màn hình cùng xem; View gắn việc nghe vào vòng đời bằng `.task(id:)`, rời màn hình là stream kết thúc và vòng hỏi dừng. Việc chạy song song dùng structured concurrency (`withTaskGroup`, `Concurrently.results` giới hạn số task, gom lỗi từng phần). Code cần chờ (chu kỳ đọc log, debounce ô tìm kiếm) nhận `any Clock<Duration>` qua `init` như nhận `any CIAPI`, nên test dùng đồng hồ giả, không chờ thời gian thật. Xem [Swift Concurrency nâng cao](bai-26-swift-concurrency.md).
- **Server-Sent Events (Bài 32)**: `CIAPI` có thêm `jobEvents(id:lastEventID:)` và `statusEvents()` trả `AsyncThrowingStream`; bản mặc định trong `extension CIAPI` báo "không hỗ trợ", nên máy chủ giả cũ không phải sửa và code gọi tự quay về hỏi định kỳ. Đọc frame (`SSEParser`) và đọc sự kiện có kiểu là code thuần trong CIModels, test trên Windows. `LiveLogHub` nghe luồng job, nối lại bằng `Last-Event-ID`, chống trùng log theo vị trí byte; `JobsViewModel` và `StatusViewModel` nghe luồng trạng thái qua `StatusEventFollower` và vẫn tải lại định kỳ làm dự phòng. Xem [Server-Sent Events](bai-32-server-sent-events.md).
- **Mua trong app**: `TipStore` (`@MainActor @Observable`) bọc StoreKit 2, tạo một lần khi app khởi động và đặt vào Environment giống `ServerStore`. Logic trạng thái nằm riêng trong `TipState` để test không cần StoreKit. Xem [Mua trong app (StoreKit 2)](bai-13-storekit.md).
- **Bảo mật**: API key nằm trong **Keychain**, gửi qua header `X-API-Key`, không bao giờ nằm trong URL, deep link hay mã QR (xem [Quét mã QR](bai-12-quet-qr.md#vì-sao-không-đưa-api-key-vào-mã-qr)). Chứng chỉ tự ký chỉ được chấp nhận khi dấu vân tay khớp với cái người dùng đã đồng ý (TOFU, giống SSH). Có thể khoá app bằng Face ID: rời app thì che nội dung, mở lại phải xác thực ([chi tiết](bai-10-khoa-app-face-id.md)).

## Cấu trúc thư mục

```
CIApp.xcodeproj              ← project Xcode hoàn chỉnh (Mac: mở là chạy)
project.yml                  ← cấu hình project dạng văn bản (XcodeGen), sửa được trên Windows
Config/CIApp-Info.plist      ← App Transport Security (cho phép gọi máy trong mạng nội bộ), URL scheme ciapp://,
                               lý do xin quyền (mạng cục bộ, camera, Face ID), NSSupportsLiveActivities,
                               làm mới nền (BGTaskSchedulerPermittedIdentifiers, UIBackgroundModes),
                               Handoff (NSUserActivityTypes, Bài 30),
                               chỉ dùng mã hoá được miễn khai báo (ITSAppUsesNonExemptEncryption = NO)
Config/*.entitlements        ← App Group chung của app và widget
Config/CIAppWidget-Info.plist ← khai báo widget extension (NSExtension)
Config/Products.storekit     ← cửa hàng giả của StoreKit (3 gói ủng hộ) cho Simulator và test
Config/GoogleService-Info.plist ← cấu hình Firebase: KHÔNG có trong repo, CI ghi từ GitHub Secret
CIApp/                       ← target app: View SwiftUI và code cần framework chỉ có trên Apple
  App/                       ← CIApp (điểm khởi động), SceneRoot (gốc mỗi cửa sổ: router riêng, @SceneStorage, Bài 30),
                               RootView (tab), ServerStore (kết nối, API key),
                               AppEnvironment (đang UI test hay không, đọc tham số khởi động)
  AI/                        ← FoundationModelsLogSummarizer (@Generable, LanguageModelSession, iOS 26)
  Networking/                ← KeychainStore (lưu API key trong Keychain)
  Models/                    ← JobState+Title (tên trạng thái dịch bằng LocalizedStringResource)
  Notifications/             ← JobNotifier (thông báo, delegate)
  Background/                ← AppRefresh (BGTaskScheduler, chạy khi iOS đánh thức)
  Spotlight/                 ← CoreSpotlightIndex (CSSearchableIndex)
  Handoff/                   ← JobActivity (NSUserActivity của Handoff, đường mở chung với Spotlight, Bài 30)
  Lock/                      ← BiometricAuthenticator (Face ID), LockScreen (màn khoá)
  Widget/                    ← WidgetSummaryPublisher (ghi bản tóm tắt vào App Group, báo widget vẽ lại)
  LiveActivity/              ← LiveBuildActivities (ActivityKit)
  Intents/                   ← App Intents (Siri, Phím tắt): mở job lỗi gần nhất, xem số job đang chạy; Bài 27:
                               MarkFailureSeenIntent (nút trên widget), OpenJobsIntent (control), cả hai biên dịch
                               vào cả app lẫn widget
  Tips/                      ← TipStore (StoreKit 2: tải gói, mua, Transaction.updates)
  Offline/                   ← SwiftDataOfflineStore (@Model, ModelContainer)
  Telemetry/                 ← FirebaseTelemetry (bản Firebase thật), Telemetry+Environment (Environment của SwiftUI)
  Feedback/                  ← Feedback+SwiftUI (đổi sang SensoryFeedback, Animation, ContentTransition)
  Features/                  ← màn hình: Onboarding (+ QRScannerView, QRImageReader), Jobs, JobDetail (+ Log,
                               LiveLogSection, LogExport+Transferable, AISummarySection), Build, Status
                               (+ BuildStatsSection), Settings
  DesignSystem/              ← token màu/khoảng cách/cỡ chữ (Tokens), SectionHeader,
                               ReadableContentWidth (thu nội dung vào giữa trên iPad)
  Resources/                 ← Assets, Localizable.xcstrings (vi + en), PrivacyInfo.xcprivacy (Privacy
                               Manifest: lý do dùng UserDefaults, dữ liệu Firebase thu thập)
Packages/CIKit/              ← package nội bộ (Bài 21, xem docs/bai-21-chia-module.md); Package.swift khai báo 5 module của
                               app, CISnapshot (chỉ test dùng, Bài 22) và macro (Bài 31); Package.resolved ghim swift-syntax
  Sources/CIShared/          ← dùng chung với UI test và widget: LaunchArgument, AccessibilityID, AppTab, DeepLink,
                               TipProduct, AppConfig (tên Keychain, URL, thời gian làm mới…), AppInfo
  Sources/CIModels/          ← Job, ServerInfo, JSONValue, CIDate, LogText, LogBuffer, JobList, BuildForm;
                               dùng chung với widget: JobSummary, JobSummaryStore (App Group), BuildActivity
                               (dữ liệu Live Activity), SeenFailure (nút "Đã xem" của widget, Bài 27),
                               SSEParser, JobStreamEvent, StatusStreamEvent (Server-Sent Events, Bài 32)
  Sources/CINetworking/      ← CIAPI, HTTPCIClient, ServerAddress, TrustDelegate, DemoCIServer (máy chủ giả lập)
  Sources/CIFeatures/        ← ViewModel và logic thuần theo tính năng: Jobs (JobsViewModel, JobSearch, JobFormat),
                               JobDetail (JobDetailViewModel, LogViewModel, LiveLogHub, LogSearch, LogExport),
                               Concurrency (Concurrently: TaskGroup có giới hạn), Streaming (StatusEventFollower,
                               RetryBackoff: luồng trạng thái, Bài 32), Build, Status (StatusViewModel,
                               BuildStats), Onboarding (ServerQRCode), Navigation (AppRouter, ReadableWidth),
                               Restoration (SceneRestoration: bản lưu của cửa sổ, JobHandoff, Bài 30),
                               AI (LogSummary, LogSummaryViewModel, FakeLogSummarizer), Notifications (JobWatcher,
                               SeenJobs), Background (BackgroundRefresh), Spotlight (JobSpotlight), Lock (AppLock),
                               Widget (JobSummaryPublishing), LiveActivity (BuildActivityWatcher), Intents (IntentLogic),
                               Tips (TipState), Offline (OfflineCachePolicy, OfflineStore), Telemetry (Telemetry,
                               FeatureFlags), Feedback (FeedbackRules), Localization (LocaleFormat: ngày giờ, thời
                               lượng, phần trăm, dung lượng theo Locale, Bài 28)
  Sources/CIWidgetUI/        ← SwiftUI dùng chung với widget: JobSummaryWidgetView (+ SeenButtonLabel), BuildActivityViews
                               (màn hình khoá, Dynamic Island)
  Sources/CISnapshot/        ← chỉ test dùng (Bài 22): SnapshotImage, PNGCodec, Inflate (DEFLATE), ImageDiff,
                               SnapshotVerifier (ảnh mẫu: ghi lần đầu, ghi lại, so sánh)
  Sources/CIMacros/          ← khai báo macro #URL (Bài 31, xem docs/bai-31-swift-macro.md)
  Sources/CIMacrosPlugin/    ← cài đặt macro (URLMacro, swift-syntax): chạy trên máy build lúc biên dịch, không vào app
  Tests/                     ← unit test (Swift Testing) theo module: CISharedTests, CIModelsTests, CINetworkingTests,
                               CIFeaturesTests, PrivacyManifestTests, CISnapshotTests, CIMacrosTests (chỉ swift test);
                               performance test (XCTest) CIPerformanceTests; chạy bằng `swift test` trên Windows/Linux
CIAppTests/                  ← unit test cần app đã build (Info.plist, Keychain, SwiftData, StoreKit, vẽ ảnh widget),
                               snapshot test (ComponentSnapshotTests, ViewSnapshot) và ảnh mẫu (__Snapshots__/)
CIAppUITests/                ← UI test luồng chính, thông báo, khoá Face ID, Live Activity, tìm kiếm và
                               chia sẻ, split view (iPad), hiệu ứng chuyển động, Firebase tắt khi UI test,
                               tóm tắt bằng AI (bản giả), log trực tiếp và tìm trong log, bố cục phải sang trái
                               và ngôn ngữ giả (Bài 28), khôi phục trạng thái và Handoff (Bài 30), chụp màn
                               hình, kiểm tra trợ năng
CIAppWidget/                 ← widget extension (WidgetKit): TimelineProvider, cấu hình widget,
                               Live Activity (ActivityConfiguration, Dynamic Island), control Trung tâm điều khiển
                               (OpenJobsControl, iOS 18), WidgetBundle (@main), PrivacyInfo.xcprivacy riêng của extension
Gemfile, fastlane/           ← fastlane (Bài 25): lane test, build_unsigned, screenshots; beta, release
                               viết sẵn cho khi có tài khoản trả phí (xem docs/bai-25-phat-hanh.md)
.swiftformat, .swiftlint.yml ← quy tắc định dạng và kiểm tra code
.github/workflows/           ← lint.yml (Linux), ci.yml (macOS), release.yml
```

## Bundle ID và các tên định danh

iOS nhận ra app qua **Bundle ID** (`io.github.dynonexsoft.ciapp`, tên miền đảo ngược). Nhiều tên khác ghép từ nó, và mỗi tên
phải khớp từng ký tự với một nơi khai báo khác: sai một ký tự thì không lỗi biên dịch mà lỗi lúc chạy (widget không đọc được
dữ liệu, iOS từ chối lên lịch làm mới nền, không mua được gói ủng hộ).

| Tên | Giá trị | Phải khớp với |
| --- | --- | --- |
| Bundle ID app / widget | `…ciapp`, `…ciapp.widget` | `PRODUCT_BUNDLE_IDENTIFIER` của từng target |
| App Group (Bài 11) | `group.…ciapp` | `Config/CIApp.entitlements`, `Config/CIAppWidget.entitlements` |
| Tác vụ làm mới nền (Bài 23) | `…ciapp.refresh` | `BGTaskSchedulerPermittedIdentifiers` trong Info.plist |
| Loại activity Handoff (Bài 30) | `…ciapp.view-job` | `NSUserActivityTypes` trong Info.plist |
| Gói ủng hộ (Bài 13) | `…ciapp.tip.small/medium/large` | `Config/Products.storekit`, App Store Connect |
| Control (Bài 27) | `…ciapp.OpenJobsControl` | iOS lưu lại khi người dùng thêm control |

Cả repo chỉ ghi Bundle ID ở hai chỗ chính:

- **Swift:** `AppIdentifiers.app` trong `Packages/CIKit/Sources/CIShared/AppIdentifiers.swift`; mọi tên ở bảng trên ghép từ đây.
- **Xcode:** biến build `APP_BUNDLE_ID` (và `APP_GROUP_ID`) trong `project.yml`. Info.plist và entitlements ghi
  `$(APP_BUNDLE_ID)…`, Xcode thay bằng giá trị thật khi build.

Vì sao Swift không đọc `Bundle.main.bundleIdentifier` lúc chạy: giá trị đó chỉ đúng trong app. Trong widget nó là
`…ciapp.widget`, trong UI test là bộ chạy test `…ciapp.uitests`, khi `swift test` trên Windows là chương trình chạy test.
Các tên như App Group hay mã gói StoreKit cũng không do iOS suy ra từ Bundle ID, chỉ là quy ước đặt tên, nên code cần
một giá trị cố định, giống nhau ở mọi tiến trình.

Vài file không hiểu biến build nên vẫn ghi chuỗi: `Config/Products.storekit`, `fastlane/`, `ci/push-demo.apns`, `env` của
`.github/workflows/ci.yml`. Test `AppIdentifierUsageTests` (CISharedTests, chạy được trên Windows) kiểm tra các file đó khớp
`AppIdentifiers.app`, và không file Swift nào khác ghi tay Bundle ID; `AppIdentifiersBuildTests` (CIAppTests, trên CI) kiểm
tra app đã build có đúng Bundle ID và Info.plist đã được thay `$(…)`.

## Đa ngôn ngữ

Ngôn ngữ gốc là **tiếng Việt** (chuỗi viết thẳng trong code). Bản dịch nằm trong `CIApp/Resources/Localizable.xcstrings`. Thêm một chuỗi mới vào giao diện thì phải thêm bản dịch tiếng Anh vào file này. Dữ liệu từ máy chủ (tên action, log, mô tả tham số) và chữ do mô hình AI sinh ra hiển thị nguyên văn bằng `Text(verbatim:)`. Trên iPhone, đổi ngôn ngữ riêng cho app ở **Cài đặt → CI → Ngôn ngữ**. Widget extension biên dịch chung file `Localizable.xcstrings` này (xem `project.yml`), nên không có catalog riêng. Chuỗi trong các module của `Packages/CIKit` cũng tra trong catalog này (bundle chính của app hay widget); Xcode không tự lấy chúng từ code package, nên chúng được thêm tay với `"extractionState": "manual"` (xem [Chia module](bai-21-chia-module.md#đa-ngôn-ngữ-trong-module)).

Bài 28 ([Bản địa hoá nâng cao](bai-28-ban-dia-hoa.md)):

- **Số nhiều**: chuỗi có số dùng `variations` → `plural` trong String Catalog (tiếng Anh `one`/`other`; tiếng Việt
  chỉ có `other` nên khoá dùng cho mọi số); câu có hai số dùng `substitutions`. Code không đổi, vẫn là
  `Text("Tính trên \(n) job gần nhất.")`.
- **Định dạng theo vùng**: ngày giờ, thời lượng, phần trăm, dung lượng dùng `FormatStyle`, không ghép tay. Phần
  định dạng thành chuỗi nằm trong `LocaleFormat` (module `CIFeatures`), nhận `Locale` làm tham số: View truyền
  `@Environment(\.locale)`, unit test truyền `Locale` cố định và chạy được trên Windows.
- **Phải sang trái**: bố cục chỉ dùng `.leading`/`.trailing` nên tự lật; log (chữ của terminal) luôn giữ chiều trái
  sang phải bằng `.environment(\.layoutDirection, .leftToRight)`.
- `ci/check-translations.py` kiểm tra mọi nhánh của bản dịch (dạng số nhiều, substitution), có test riêng.
