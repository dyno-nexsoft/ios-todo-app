# Bài 20: Vận hành app với Firebase (Crashlytics, Analytics, Remote Config)

[← Bài 19](bai-19-animation-va-haptics.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 21 →](bai-21-chia-module.md)

App đã ra tay người dùng thì lập trình viên không còn thấy màn hình của họ. Bài 20 thêm ba dịch vụ của
Firebase để biết app chạy ra sao ngoài thực tế:

| Dịch vụ | Trả lời câu hỏi | Trong app này |
| --- | --- | --- |
| **Crashlytics** | App có bị crash không, crash ở dòng nào, trước đó người dùng làm gì? | Crash tự bắt; lỗi không gây crash (non-fatal) khi không tải được danh sách job 3 lần liền; breadcrumb (mở tab, bắt đầu build, kết nối) |
| **Analytics** | Người dùng dùng chức năng nào? | Sự kiện `tab_opened`, `build_started`, `server_connected` |
| **Remote Config** | Đổi một giá trị của app mà không phát hành bản mới được không? | Cờ `stats_enabled` (bật/tắt mục Thống kê) và `job_refresh_seconds` (tab Job tự làm mới sau bao lâu) |

**Firebase** là bộ dịch vụ của Google cho app di động. App dùng **Firebase iOS SDK** (thư viện cài bằng
Swift Package Manager), gửi dữ liệu lên một **dự án Firebase** (bài học dùng dự án riêng `ciapp-bai-hoc`,
gói Spark miễn phí). Xem số liệu ở **Firebase Console** (<https://console.firebase.google.com>).

## Kiến trúc: Firebase nằm sau protocol

```
ViewModel, View  ──►  Telemetry (struct)          ──►  any AnalyticsTracking ─┬─ FirebaseAnalyticsTracker
                      .track(.buildStarted)            any CrashReporting    ─┼─ FirebaseCrashReporter
                      .record(NonFatalReport)                                 └─ NoOpTelemetry (không làm gì)
                 ──►  @Environment(\.featureFlags) ◄── FeatureFlagStore ──►  any FeatureFlags
                                                                               ├─ FirebaseFeatureFlags (Remote Config)
                                                                               └─ DefaultFeatureFlags (giá trị mặc định)
```

Giống `any CIAPI`: ViewModel không biết có Firebase hay không. `BuildViewModel` và `JobsViewModel` nhận
`Telemetry` qua `init` (mặc định `.disabled`), unit test truyền bản ghi lại (`RecordingTelemetry`).

| File | Có gì | Chạy `swift test` trên Windows |
| --- | --- | --- |
| `Packages/CIKit/Sources/CIFeatures/Telemetry/Telemetry.swift` | `AnalyticsEvent`, protocol `AnalyticsTracking`, `CrashReporting`, `NonFatalReport` (bỏ dữ liệu nhạy cảm khỏi lỗi), `FailureStreak` (đếm lỗi liền nhau), `TelemetryConsent` (công tắc), `TelemetrySetup` (bật hay tắt) | ✅ |
| `Packages/CIKit/Sources/CIFeatures/Telemetry/FeatureFlags.swift` | `FeatureFlagValues` (giá trị mặc định, đọc và kiểm tra giá trị từ máy chủ), protocol `FeatureFlags`, `FeatureFlagStore` | ✅ |
| `CIApp/Telemetry/FirebaseTelemetry.swift` | Bản gọi Firebase thật, khởi động Firebase | ❌ (Firebase chỉ có trên Apple) |
| `CIApp/Telemetry/Telemetry+Environment.swift` | Đặt `Telemetry` và cờ vào Environment của SwiftUI (`@Entry`) | ❌ (SwiftUI) |

`CIApp.init()` gọi `FirebaseTelemetry.start(...)` TRƯỚC mọi thứ khác, để Crashlytics bắt được cả crash
lúc khởi động. Hàm này quyết định (`TelemetrySetup.decide`):

| Tình huống | Kết quả |
| --- | --- |
| UI test (`-ui-testing`) | Tắt: không gửi số liệu giả lên dự án thật, không chờ mạng. Kể cả trên CI, nơi CÓ file cấu hình |
| Unit test (CIAppTests chạy bên trong app, Xcode đặt biến môi trường `XCTestConfigurationFilePath`…) | Tắt, cùng lý do |
| Không có `GoogleService-Info.plist` trong app | Tắt: người khác clone repo, PR từ fork, build không có secret |
| Có file, không phải UI test | `FirebaseApp.configure()`, dùng bản Firebase |

Gọi `FirebaseApp.configure()` khi thiếu file cấu hình thì Firebase làm app crash, nên app kiểm tra
`Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist")` trước.

### Ba chỗ cần chú ý với Swift 6

- **Lớp của Firebase không `Sendable`.** `RemoteConfig`, `Crashlytics` viết bằng Objective-C. App không
  giữ chúng trong thuộc tính, mỗi lần dùng gọi lại `RemoteConfig.remoteConfig()` /
  `Crashlytics.crashlytics()` (bản dùng chung). Bản Analytics, Crashlytics của app là struct không trạng
  thái nên `Sendable`, đặt được vào Environment.
- **Remote Config dùng completion handler, không dùng `try await fetchAndActivate()`**: gọi hàm async của
  một object không Sendable từ main actor thì Swift 6 báo "sending … risks causing data races". Closure
  đánh dấu `@Sendable` để không thuộc main actor (Firebase gọi nó ở luồng nền; closure thuộc main actor
  mà bị gọi ở luồng khác thì Swift 6 dừng app).
- **`@_implementationOnly import Firebase…`** trong `FirebaseTelemetry.swift`. Unit test viết
  `@testable import CIApp` mà target test không khai báo Firebase. Với `import` thường (cả
  `internal import`), trình biên dịch BẮT BUỘC tìm thấy mọi module mà CIApp import khi biên dịch test, không
  thấy thì lỗi "missing required module". Với `@_implementationOnly`, nó chỉ thử nạp, không thấy cũng
  được (hàm `getTransitiveLoadingBehavior` trong mã nguồn Swift). Đổi lại, Swift cảnh báo "using
  '@_implementationOnly' without enabling library evolution": điều kiện an toàn là không kiểu nào của
  Firebase nằm trong thuộc tính lưu trữ hay chữ ký hàm, chỉ dùng trong thân hàm. File này tuân thủ điều đó.

## Vì sao file cấu hình nằm trong GitHub Secret

`GoogleService-Info.plist` (tải từ Firebase Console) chứa mã dự án, mã app và **khoá API** của dự án.
Google nói khoá API của Firebase không phải mật khẩu (nó chỉ cho biết app thuộc dự án nào, quyền truy cập
dữ liệu do Security Rules quyết định). Nhưng repo này **public**: ai có file cũng gửi được sự kiện và báo
cáo crash giả vào dự án, làm bẩn số liệu, và GitHub sẽ cảnh báo "secret bị lộ". Nên:

- File nằm trong `.gitignore`, **không bao giờ commit**.
- Nội dung file (mã hoá base64) nằm trong GitHub Secret `FIREBASE_PLIST_BASE64`.
- `ci.yml` có bước "Cấu hình Firebase từ secret": giải mã thành `Config/GoogleService-Info.plist` trước khi
  build, trên cả 2 máy test (máy `flows` dùng luôn file đó để build `.ipa`). Chỉ chạy `plutil -lint` để kiểm tra, không in nội dung.
  Không có secret (PR từ fork) thì bỏ qua.

### Đưa file vào app mà không bắt buộc phải có

`project.yml` **không** khai báo file này trong `sources`, kể cả với `optional: true`. Đã kiểm tra mã
nguồn XcodeGen: `optional` chỉ tắt bước kiểm tra lúc sinh project, file vẫn được đưa vào Copy Bundle
Resources; khi build mà file không có thì Xcode báo `Build input file cannot be found`. Lại thêm bước
sinh project của CI (`.github/actions/xcodegen`) chạy trước khi ghi file từ secret.

Thay vào đó target CIApp có script chạy cuối mỗi lần build, **"Chép GoogleService-Info.plist (nếu
có)"**: có `Config/GoogleService-Info.plist` thì chép vào trong app, không có thì xoá bản cũ (nếu có) và
in một dòng thông báo. Project sinh ra giống hệt nhau dù có file hay không. Script ghi vào trong app mà
không khai báo `inputFiles` (vì file có thể không tồn tại), nên target tắt `ENABLE_USER_SCRIPT_SANDBOXING`.

## Người khác clone repo thì sao

Không cần làm gì: build và chạy bình thường, Firebase tắt hẳn (không gửi gì đi đâu), các cờ dùng giá trị
mặc định, mục **Cài đặt → Báo cáo lỗi** ghi "Bản app này không bật Firebase nên không gửi gì." (UI test cũng thấy dòng này).

Muốn thử Firebase với dự án của riêng mình:

1. Tạo dự án trên Firebase Console, thêm app iOS với Bundle ID `io.github.dynonexsoft.ciapp` (hoặc Bundle
   ID của bạn: biến `APP_BUNDLE_ID` trong `project.yml`).
2. Tải `GoogleService-Info.plist`, đặt vào `Config/` (git đã bỏ qua file này).
3. Build lại. Fork trên GitHub thì tạo secret `FIREBASE_PLIST_BASE64` với nội dung `base64` của file:
   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("Config\GoogleService-Info.plist")) | Set-Clipboard
   ```

## Quyền riêng tư

- **Chỉ gửi sự kiện chung**, liệt kê sẵn trong `enum AnalyticsEvent`: tên tab, "đã bắt đầu build", "kết nối
  demo hay máy chủ thật". Không gửi địa chỉ máy chủ, API key, tên job, tên nhánh, log.
- **Lỗi non-fatal chỉ còn loại lỗi và mã lỗi** (`NonFatalReport`): `URLError` chứa địa chỉ máy chủ trong
  `userInfo`, lỗi máy chủ chứa câu chữ tự do, nên đều bị bỏ. Ví dụ `CIError.server` + mã HTTP 503.
- Ngoài các sự kiện trên, Analytics **tự thu thập** vài sự kiện chung (`first_open`, `session_start`,
  `screen_view`…) và thông tin thiết bị (loại máy, phiên bản iOS, quốc gia, ngôn ngữ), gắn với một mã cài
  đặt ngẫu nhiên, không gắn với tên hay email.
- **Không đọc được IDFA** (mã quảng cáo): app không bao giờ hỏi quyền App Tracking Transparency, nên iOS
  chỉ trả về IDFA toàn số 0. Lưu ý (Bài 25 đọc lại `Package.swift` của Firebase 13.3.0 và GoogleAppMeasurement
  13.2.0): product `FirebaseAnalytics` có kéo theo `GoogleAppMeasurementIdentitySupport` (link AdSupport) và
  `GoogleAdsOnDeviceConversion`; từ sau Bài 32 app dùng product `FirebaseAnalyticsCore`, không có hai thư viện đó. Xem
  [Chuẩn bị phát hành](bai-25-phat-hanh.md#firebase-và-idfa).
- **Công tắc "Gửi báo cáo lỗi ẩn danh"** trong Cài đặt, **mặc định tắt**: App Store (Guideline 5.1.1(ii)) yêu cầu người dùng đồng ý trước khi app thu thập dữ liệu, kể cả ẩn danh. Info.plist có `FIREBASE_ANALYTICS_COLLECTION_ENABLED` và `FirebaseCrashlyticsCollectionEnabled` bằng `NO`, nên trước khi bật công tắc Firebase không gửi gì. Muốn xem số liệu trên Console thì bật công tắc. Tắt thì Analytics ngừng ngay; Crashlytics
  ngừng gửi breadcrumb và lỗi non-fatal ngay, còn crash thì ngừng ghi từ lần mở app sau (giới hạn của
  `setCrashlyticsCollectionEnabled`).

## Crashlytics

- **Crash**: không cần code gì. Crash xảy ra thì báo cáo được lưu trên máy và **gửi ở lần mở app sau**.
- **Non-fatal**: tab Job tự làm mới mỗi 5 giây. Không tải được 3 lần liền thì báo MỘT lần
  (`FailureStreak`), thành công thì đếm lại. Mất mạng một giờ là 720 lần lỗi: báo hết thì tốn pin và ngập
  Crashlytics. Báo cáo có `context = job_list` và `consecutive_failures`.
- **Breadcrumb**: mỗi sự kiện Analytics cũng ghi một dòng log vào Crashlytics (`tab_opened tab=jobs`),
  gửi kèm báo cáo lỗi tiếp theo.

### Ký hiệu gỡ lỗi (dSYM)

Báo cáo crash chỉ có địa chỉ bộ nhớ; Crashlytics cần file **dSYM** (sinh ra khi build Release) để đổi thành
tên hàm và số dòng. Bài này **chưa** tự tải dSYM lên, nên crash từ bản `.ipa` hiện thành "missing dSYM".
Lý do chưa thêm: script của Firebase đọc `GoogleService-Info.plist` trong app và dừng build với lỗi khi
thiếu file (build trên máy người khác, PR từ fork), còn sandbox của Xcode cần khai báo đủ file đầu vào.

Cách làm khi cần:

- **Trong Xcode (Mac)**: thêm Run Script ở cuối target CIApp:
  `"${BUILD_DIR%/Build/*}/SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/run"`, với Input Files
  theo [tài liệu Firebase](https://firebase.google.com/docs/crashlytics/ios/get-deobfuscated-reports)
  (dSYM, Info.plist của dSYM, `GoogleService-Info.plist` trong app, file thực thi). Bọc trong
  `if [ -f "$SRCROOT/Config/GoogleService-Info.plist" ]` để build không có Firebase vẫn chạy.
- **Trên CI**: sau bước build `.ipa`, chạy `upload-symbols` (có trong thư mục
  `SourcePackages/checkouts/firebase-ios-sdk/Crashlytics/`) với `-gsp Config/GoogleService-Info.plist -p ios`
  và đường dẫn thư mục `.dSYM` trong `build/Build/Products/Release-iphoneos/`.

## Remote Config

Cờ và giá trị mặc định nằm **trong app** (`FeatureFlagValues`). Trên Console chưa tạo tham số, mất mạng
hay không có Firebase thì app dùng mặc định. Giá trị máy chủ gửi về mà đọc không được (ví dụ "abc" cho một
số) thì cũng dùng mặc định.

| Tham số (Console) | Kiểu | Mặc định trong app | Tác dụng |
| --- | --- | --- | --- |
| `stats_enabled` | Boolean | `true` | `false` thì ẩn mục Thống kê (biểu đồ) ở tab Máy chủ |
| `job_refresh_seconds` | Number | `5` | Tab Job tự làm mới sau bao nhiêu giây. App giới hạn trong 2–60 |

**Khi nào app thấy giá trị mới**: mỗi lần mở app, `RootView` gọi `FeatureFlagStore.refresh()`
(`fetchAndActivate`), xong là các màn hình dùng giá trị mới ngay. Bản Debug hỏi máy chủ mỗi lần mở app; bản
Release (file `.ipa`) tối đa mỗi giờ một lần (Firebase mặc định 12 giờ, và chặn nếu hỏi quá dày).

## Xem số liệu ở đâu trong Firebase Console

Mở dự án `ciapp-bai-hoc` ở <https://console.firebase.google.com>. Tên nhóm ở thanh bên trái (Run, Analytics)
có thể đổi theo phiên bản Console: không thấy thì tìm theo tên dịch vụ.

| Muốn xem | Vào | Ghi chú |
| --- | --- | --- |
| Crash, lỗi non-fatal | **Run → Crashlytics** | Lần đầu mở trang này, Console có thể yêu cầu bấm bật Crashlytics. Báo cáo hiện sau vài phút, sau khi mở lại app. Lọc "Non-fatals" để xem lỗi tải danh sách |
| Sự kiện Analytics | **Analytics → Events**, **Analytics → Realtime** | Báo cáo Events có độ trễ tới 24 giờ; Realtime thấy trong vài phút |
| Sự kiện ngay lập tức khi thử | **Analytics → DebugView** | Chỉ khi app chạy với tham số `-FIRDebugEnabled` (Xcode: Scheme → Run → Arguments) |
| Cờ tính năng | **Run → Remote Config** | Thêm tham số đúng tên và kiểu ở bảng trên, bấm **Publish changes** |

## Gửi thử một crash

App không có nút làm crash (một nút như vậy trong bản phát hành là lỗi). Để thử:

1. Tạm thêm một nút vào màn hình nào đó (chỉ trên nhánh thử, không merge):
   ```swift
   Button("Thử crash") { fatalError("Thử Crashlytics") }
   ```
2. Build có Firebase: trên Mac thì chạy bằng Xcode với `GoogleService-Info.plist` trong `Config/`; trên
   Windows thì đẩy nhánh lên để CI build `.ipa` (CI có secret), rồi cài bằng Sideloadly
   ([Cài lên iPhone](cai-len-iphone.md)).
3. **Không chạy kèm debugger**: debugger của Xcode chặn Crashlytics ghi crash. Chạy từ Xcode xong thì bấm
   Stop, rồi mở app từ màn hình chính.
4. Bấm nút: app tắt. **Mở lại app**: lúc này báo cáo mới được gửi.
5. Vài phút sau, xem ở **Crashlytics** trên Console (không có dSYM thì báo cáo ghi "missing dSYM", xem trên).

Thử lỗi non-fatal thì không cần sửa code: kết nối máy chủ thật, tắt Wi-Fi, để tab Job mở hơn 15 giây (3 lần
tự làm mới), bật lại mạng rồi mở lại app.

## Kiểm tra

| Ở đâu | Kiểm tra gì |
| --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/TelemetryTests.swift` (Windows và CI) | Tên sự kiện đúng quy định của Analytics; `NonFatalReport` bỏ địa chỉ máy chủ, câu lỗi, dấu vân tay; `FailureStreak` báo đúng một lần; khi nào bật Firebase (UI test, unit test, thiếu file); công tắc mặc định tắt; đọc và giới hạn giá trị cờ; `FeatureFlagStore` với Remote Config giả; `BuildViewModel` gửi `build_started`; `JobsViewModel` báo non-fatal sau 3 lần lỗi |
| `CIAppUITests/CrashReportSettingsTests.swift` (CI, máy `flows`) | App chạy được khi UI test (Firebase tắt), mục Báo cáo lỗi ghi "không bật Firebase", công tắc bật/tắt được; ảnh `32-bao-cao-loi` |
| Chưa kiểm được tự động | Gửi thật lên Firebase (UI test cố ý tắt). Kiểm bằng tay theo các bước ở trên, với bản `.ipa` của CI |

**CI kiểm tra bài này thế nào:** các test trong `TelemetryTests.swift` chạy hai lần: trong `swift test` của lint.yml (Linux), và trong scheme `CIApp` của ci.yml (máy `flows`, cùng các test của package CIKit). Máy `flows` còn chạy UI test `CrashReportSettingsTests.testFirebaseIsOffDuringUITests`, chụp `docs/screenshots/32-bao-cao-loi.png` (đăng vào comment PR). Trước khi build, bước "Cấu hình Firebase từ secret" của `ci.yml` ghi file cấu hình nếu có secret; log của bước chỉ báo có hay không, không in nội dung.

## Giới hạn

- **Trên Windows** chạy được `Telemetry.swift`, `FeatureFlags.swift` và các ViewModel dùng chúng (`swift test`). `FirebaseTelemetry.swift` cần Firebase iOS SDK, chỉ biên dịch trên CI macOS.
- **Không cần tài khoản Apple trả phí**: dự án Firebase dùng gói Spark miễn phí (cần tài khoản Google). Muốn thấy số liệu thật trên Console thì phải chạy bản có `GoogleService-Info.plist` trên **iPhone thật**: bản `.ipa` của CI cài bằng Sideloadly ([Cài lên iPhone](cai-len-iphone.md)), rồi bật công tắc trong Cài đặt. UI test trên CI luôn tắt Firebase.
- **DebugView** (`-FIRDebugEnabled`) và Run Script tải dSYM cần Xcode trên Mac.
- Fork hay clone repo không có secret: app vẫn build và chạy, Firebase tắt, cờ dùng giá trị mặc định.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Telemetry.swift](../Packages/CIKit/Sources/CIFeatures/Telemetry/Telemetry.swift): `AnalyticsEvent` (tên, tham số, breadcrumb), `NonFatalReport`, `FailureStreak`, `TelemetryConsent`, `TelemetrySetup.decide`.
2. [FeatureFlags.swift](../Packages/CIKit/Sources/CIFeatures/Telemetry/FeatureFlags.swift): `FeatureFlagValues(lookup:)` (đọc, kiểm tra, giới hạn 2–60), `FeatureFlagStore`.
3. [TelemetryTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/TelemetryTests.swift): quy định đặt tên của Analytics viết thành test (`followsFirebaseNamingRules`), Remote Config giả.
4. [CIApp.swift](../CIApp/App/CIApp.swift): `FirebaseTelemetry.start(...)` gọi trước mọi thứ khác; [RootView.swift](../CIApp/App/RootView.swift): `featureFlags.refresh()` và sự kiện `serverConnected`.
5. [FirebaseTelemetry.swift](../CIApp/Telemetry/FirebaseTelemetry.swift): `@_implementationOnly import`, kiểm tra có file cấu hình trước `FirebaseApp.configure()`, completion handler `@Sendable` của Remote Config.
6. [Telemetry+Environment.swift](../CIApp/Telemetry/Telemetry+Environment.swift): đưa `Telemetry` và cờ vào Environment bằng `@Entry`.

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `FailureStreak.recordFailure()`, đổi `count == threshold` thành `count >= threshold`. Chạy `swift test --package-path Packages/CIKit`: `reportsOnceWhenReachingThreshold` và `repeatedJobListFailureIsReportedOnce` đỏ.
   Gợi ý: mất mạng một giờ là 720 lần tự làm mới lỗi. Với `>=`, Crashlytics nhận bao nhiêu báo cáo?
2. **Thứ tự kiểm tra quan trọng.** Trong `TelemetrySetup.decide`, chuyển dòng kiểm tra `hasConfigFile` lên đầu (có file thì trả `.firebase` ngay). `firebaseOnlyWithConfigFileAndNotTesting` đỏ.
   Gợi ý: máy CI **có** file cấu hình (từ secret). Đọc chú thích đầu hàm `decide`.
3. **Mở rộng.** Thêm sự kiện `case logShared` (tên `"log_shared"`, không tham số) vào `AnalyticsEvent`, thêm nó vào `allEvents` của `AnalyticsEventTests`. Sau đó thử đặt tên `"firebase_log_shared"` để thấy `followsFirebaseNamingRules` đỏ, rồi đổi lại.
   Gợi ý: hai `switch` trong `name` và `parameters` phải có case mới. Gọi nó trong `LogView` (đọc `@Environment(\.telemetry)`) là bước sau, chỉ CI biên dịch được.
4. **Xem CI bắt lỗi.** Đổi mặc định `statsEnabled = true` thành `false` trong `FeatureFlagValues`. Trên Windows `defaultsWhenServerHasNothing` đỏ. Đẩy nhánh lên: UI test dùng giá trị mặc định (Firebase tắt), nên `StatsChartTests` trên máy `flows` đỏ và ảnh `26-thong-ke`, `27-thong-ke-toi` không còn biểu đồ.
   Gợi ý: đây đúng là việc Remote Config làm từ xa (tắt mục Thống kê) mà không phát hành bản mới; xem `StatusView.swift`.

**Tự kiểm tra:**

1. Vì sao ViewModel chỉ biết `Telemetry` / `any AnalyticsTracking`, không gọi thẳng Firebase?
2. Vì sao `GoogleService-Info.plist` không được commit dù Google nói khoá API Firebase không phải mật khẩu?
3. Vì sao UI test và unit test luôn tắt Firebase, kể cả trên CI có file cấu hình?
4. `NonFatalReport` bỏ những gì khỏi lỗi, và vì sao?
5. Giá trị Remote Config đọc không được (ví dụ `"abc"`) hoặc ngoài khoảng thì app làm gì?

<details>
<summary>Gợi ý trả lời</summary>

1. Để test được trên Windows với bản ghi lại (`RecordingTelemetry`), và app chạy bình thường khi không có Firebase (fork, UI test).
2. Repo public: ai có file cũng gửi được sự kiện và báo cáo crash giả vào dự án, làm bẩn số liệu; GitHub cũng cảnh báo secret bị lộ.
3. Để không gửi số liệu giả lên dự án thật và không chờ mạng; máy CI có file cấu hình (từ secret) nên phải xét test trước.
4. Bỏ địa chỉ máy chủ (trong `userInfo` của `URLError`) và câu lỗi tự do; chỉ giữ loại lỗi và mã lỗi.
5. Dùng giá trị mặc định trong app; số ngoài khoảng 2–60 thì bị kẹp vào khoảng đó.

</details>
