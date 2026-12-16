# Bài 21: Chia code thành module

[← Bài 20](bai-20-firebase.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 22 →](bai-22-snapshot-va-hieu-nang.md)

Trước Bài 21, mọi file Swift của app nằm chung một module `CIApp`: file nào cũng thấy mọi kiểu của file khác,
widget extension và UI test phải **biên dịch lại** vài thư mục của app (`CIApp/WidgetShared`, `CIApp/Shared`),
còn `swift test` trên Windows dùng một `Package.swift` ở gốc repo liệt kê từng file một.

Bài này tách phần không phụ thuộc giao diện của app thành **package Swift nội bộ** `CIKit` (thư mục
`Packages/CIKit`) gồm 5 module. Hành vi của app không đổi: cùng màn hình, cùng UI test, cùng ảnh chụp.

## Sơ đồ phụ thuộc

```
                      ┌──────────────── app CIApp (SwiftUI, Keychain, SwiftData, StoreKit, Firebase…) ─┐
                      │                                                                              │
CIShared ◄── CIModels ◄── CINetworking ◄── CIFeatures ◄──────────────────────────────────────────────┤
   ▲            ▲                                                                                    │
   │            └──── CIWidgetUI ◄──────────────────────────────────────────────────────────────────┘
   │                     ▲
   │                     └──── widget extension CIAppWidget (cùng với CIShared, CIModels)
   └──── UI test CIAppUITests

CIMacrosPlugin (macro, dùng swift-syntax) ◄┄┄ CIMacros ◄── CIShared          (Bài 31: macro #URL)
```

Mũi tên `A ◄── B` nghĩa là **B import A**. Mũi tên chấm `◄┄┄` của Bài 31 nghĩa là `CIMacros` gọi macro trong
`CIMacrosPlugin` lúc biên dịch (`#externalMacro`), không import nó.

Module ở dưới không biết gì về module ở trên: `CIModels` không
import `CINetworking`, `CIFeatures` không biết có app hay widget. Trình biên dịch giữ quy tắc này giúp ta:
lỡ dùng một kiểu của module trên là báo lỗi "cannot find type", và SwiftPM không cho hai module import vòng
qua nhau.

| Module | Chứa gì | Ai dùng |
| --- | --- | --- |
| `CIShared` | `LaunchArgument`, `AccessibilityID`, `AppTab`, `DeepLink`, `TipProduct`, `AppConfig`, `AppInfo` | app, widget, **UI test** |
| `CIModels` | `Job`, `JobState`, `ServerHealth` + `ServerStatus` (file `ServerInfo.swift`), `JSONValue`, `LogBuffer`, `BuildForm`, `JobSummary` + `JobSummaryStore` (App Group), `SeenFailureStatus` + `SeenFailureStore` (nút "Đã xem" của widget, Bài 27), `BuildActivityAttributes` (dữ liệu Live Activity) | app, widget |
| `CINetworking` | `CIAPI` (protocol), `HTTPCIClient`, `ServerAddress`, `TrustDelegate`, `DemoCIServer` (máy chủ giả lập) | app |
| `CIFeatures` | ViewModel (`@MainActor @Observable`) và logic thuần của từng tính năng: `JobsViewModel`, `AppRouter`, `AppLock`, `JobWatcher`, `OfflineCache`, `Telemetry`, `LogSummaryViewModel`… | app |
| `CIWidgetUI` | View SwiftUI của widget (`JobSummaryWidgetView`) và Live Activity (`BuildActivityLockScreenView`, `BuildActivityIslandRegion`) | widget, app (ảnh chụp trong unit test) |

Bài 31 thêm `CIMacros`: khai báo macro `#URL("…")` (URL viết sẵn, kiểm tra lúc biên dịch). Phần cài đặt là
target macro `CIMacrosPlugin`, dùng thư viện ngoài swift-syntax, build cho **máy build** và chạy lúc biên dịch,
không nằm trong app. `CIShared` import `CIMacros` (cho `AppConfig.sourceCodeURL`), nên app, widget và UI test
build macro mà không phải khai báo thêm gì trong `project.yml`. Xem [Tự viết Swift macro](bai-31-swift-macro.md).

Bài 22 thêm module thứ sáu, `CISnapshot` (đọc/ghi PNG, so ảnh với ảnh mẫu), đứng riêng, không phụ thuộc
module nào. App không dùng nó, chỉ `CIAppTests` (snapshot test) dùng. Xem
[Snapshot test và performance test](bai-22-snapshot-va-hieu-nang.md).

Phần **ở lại** target app (`CIApp/`): mọi View SwiftUI của app, và code gọi framework chỉ có trên nền tảng
Apple mà unit test trên Windows không cần: `KeychainStore` (Security), `SwiftDataOfflineStore` (SwiftData),
`TipStore` (StoreKit), `FirebaseTelemetry` (Firebase), `FoundationModelsLogSummarizer` (Foundation Models),
`AppRefresh` (BackgroundTasks), `CoreSpotlightIndex`, `LiveBuildActivities` (ActivityKit),
`JobState+Title` (`LocalizedStringResource`)…

## Vì sao chia ở những chỗ này

- **CIShared nhỏ nhất có thể.** UI test chạy app ở tiến trình khác, không `import CIApp` được, nhưng cần đúng
  tên tham số khởi động và accessibility identifier của app. Module này chỉ chứa những tên gọi đó (không
  `Job`, không mạng), nên UI test kéo theo rất ít code.
- **CIModels tách khỏi CINetworking** vì widget cần dữ liệu (bản tóm tắt job, dữ liệu Live Activity) nhưng
  **không bao giờ gọi mạng**: app ghi bản tóm tắt vào App Group, widget chỉ đọc. Widget không phụ thuộc
  `CINetworking` hay `CIFeatures`, nên `HTTPCIClient` không nằm trong file chạy của widget.
- **CIFeatures không import SwiftUI.** ViewModel chỉ dùng Foundation và Observation, nên chạy được
  `swift test` trên Windows/Linux. View nằm ở app, đọc ViewModel qua `@State`/`@Bindable` như trước.
- **CIWidgetUI là module SwiftUI duy nhất trong package**, vì giao diện widget phải dùng chung giữa widget
  extension (vẽ thật) và app (unit test vẽ widget thành ảnh 19, 20, 23, 24). Trên Windows/Linux không có
  SwiftUI: file của module nằm trong `#if canImport(SwiftUI)`, ở đó module biên dịch thành rỗng.
- **Không tách quá nhỏ.** 5 module là đủ để thấy ranh giới; mỗi module thêm là thêm một dòng trong
  `Package.swift`, `project.yml` và một lần quyết định `public`/`package`.

## public, package, internal

Trong một module, mọi thứ mặc định là `internal`: file khác **cùng module** thấy được, module khác thì không.
Khi đã chia module, mỗi khai báo phải chọn một trong ba mức:

| Mức | Ai thấy | Dùng khi | Ví dụ |
| --- | --- | --- | --- |
| `public` | mọi module import nó, kể cả app, widget, UI test | app hoặc widget dùng | `public struct Job`, `public final class JobsViewModel`, `public protocol CIAPI` |
| `package` | các module **trong cùng package CIKit**, app không thấy | module khác trong CIKit cần, app thì không | `package enum JobList` (gộp trang, chỉ ViewModel dùng), `package enum CIDate`, `Job.actionParams`, `DeepLink.scheme` |
| `internal` | chỉ trong module đó (và test qua `@testable import`) | chi tiết bên trong | `TrustDelegate` (chỉ `HTTPCIClient` tạo), `BuildActivityIcon` |

`package` có từ Swift 5.9: SwiftPM truyền cho mọi target của một package cùng một `-package-name`, nên
`CIFeatures` gọi được `JobList.merge` của `CIModels`, còn app thì không thấy hàm này dù đã `import CIModels`.
Nhờ vậy giao diện công khai (thứ app phải biết) nhỏ hơn nhiều so với "cái gì module khác cần".

Vài điều trình biên dịch bắt sửa khi chia module:

- **init tự sinh chỉ là `internal`.** Struct có init tự sinh (memberwise init) theo các thuộc tính, nhưng init
  này không bao giờ `public`. App tạo `Job(...)` hay `JobSummary(...)` thì struct phải viết
  `public init(...)` tường minh.
- **Kiểu public không tự là `Sendable`.** Trong một module, Swift tự suy ra struct/enum chỉ chứa giá trị
  `Sendable` là `Sendable`. Với kiểu `public`, Swift không suy ra (để module khác không phụ thuộc vào chi
  tiết bên trong), nên phải ghi `: Sendable` cho kiểu đi qua ranh giới module (ví dụ `AppTab`,
  `DeepLink`, `LogSummaryViewModel.Phase`).
- **Hàm đáp ứng protocol public phải public.** `HTTPCIClient` đáp ứng `public protocol CIAPI`, nên mọi hàm của
  protocol trong `HTTPCIClient` cũng phải `public`.
- **Chữ ký public chỉ dùng kiểu public.** Hàm `public` không được nhận hay trả kiểu `package`/`internal`; giá
  trị mặc định của tham số cũng vậy.
- **`@testable import` chỉ trong test.** Test của package dùng `@testable import CIFeatures` để đọc phần
  `internal`. Code của app chỉ `import CIFeatures` bình thường, nên chỉ thấy phần `public`.

ViewModel vẫn là `@MainActor @Observable public final class`: `@MainActor` đi theo kiểu sang module khác,
View của app gọi nó trên main actor như trước. Dữ liệu đi giữa máy chủ (actor `DemoCIServer`, `HTTPCIClient`)
và ViewModel là struct `Sendable` (`Job`, `JobPage`, `LogChunk`…), nên Swift 6 kiểm tra được việc truyền
qua lại giữa các actor ở mọi module.

## Package nội bộ trong XcodeGen

`project.yml` khai báo package bằng đường dẫn (`path:`), không cần URL hay phiên bản vì nó nằm ngay trong repo:

```yaml
packages:
  CIKit:
    path: Packages/CIKit
```

Rồi mỗi target chọn module (product) nó cần:

```yaml
CIAppWidget:
  dependencies:
    - package: CIKit
      product: CIModels
    - package: CIKit
      product: CIWidgetUI
```

- **App** phụ thuộc cả 5 module. Module là thư viện tĩnh: code được liên kết thẳng vào file chạy của app,
  không thêm framework nào vào `CIApp.app`.
- **Widget extension** chỉ `CIShared`, `CIModels`, `CIWidgetUI`. Widget và app là hai chương trình riêng, mỗi
  bên có bản code của module mình dùng.
- **UI test** chỉ `CIShared`.
- **CIAppTests** (unit test chạy bên trong app, cần Simulator) **không** khai báo module nào. Bundle test được
  nạp vào tiến trình của app và lấy code module từ chính app (bundle loader). Nếu liên kết thêm module vào
  bundle test, mỗi kiểu sẽ có hai bản trong cùng một tiến trình. `import CIFeatures` trong test vẫn được, vì
  Xcode build module trước app và đặt chúng chung thư mục build. Ngoại lệ duy nhất là `CISnapshot` (Bài 22):
  app không liên kết module này, nên bundle test có bản duy nhất.
- **Scheme `CIApp`** chạy thêm test của từng module: `- package: CIKit/CIFeaturesTests`… Cùng các test
  `swift test` chạy trên Windows, ở đây chạy thêm trên iPhone Simulator.

## Test theo module

Mỗi module có một target test trong `Packages/CIKit/Tests/`:

| Target test | Test gì |
| --- | --- |
| `CISharedTests` | Đọc và dựng deep link; Bundle ID chỉ được ghi ở những chỗ đã biết, và các chỗ đó khớp nhau (`AppIdentifierUsageTests`) |
| `CIModelsTests` | Ngày giờ (cả đường đọc nhanh của Bài 29, `CIDateFastPathTests`), `JSONValue`, chữ trong log, `LogBuffer`, trạng thái "Đã xem" của widget (`SeenFailureStatusTests`, `SeenFailureStoreTests` trong `SeenFailureTests.swift`), bộ đọc frame SSE (`SSEParserTests`, `StreamEventDecodingTests`, `JobListUpsertTests` trong `ServerSentEventsTests.swift`, Bài 32) |
| `CINetworkingTests` | Địa chỉ máy chủ, decode JSON, dấu vân tay, `HTTPCIClient` qua `URLProtocol` giả, luồng sự kiện SSE (`EventStreamTests`, Bài 32) |
| `CIFeaturesTests` | ViewModel với máy chủ demo, điều hướng, widget, Live Activity, offline, Firebase (bản giả), AI (bản giả)… |
| `PrivacyManifestTests` | Privacy Manifest của app và widget (đọc file trong repo) |
| `CISnapshotTests` | Bộ so ảnh của snapshot test: PNG, giải nén DEFLATE, ngưỡng sai lệch, quy trình ảnh mẫu (Bài 22) |
| `CIPerformanceTests` | Thời gian các đường nóng: lọc job, thống kê, đọc JSON, cắt log (XCTest, Bài 22) |
| `CIMacrosTests` | Macro `#URL`: code sinh ra, lỗi biên dịch và đề xuất sửa (Bài 31). Chỉ chạy bằng `swift test`, không có trong scheme Xcode (target macro không build cho Simulator) |

```powershell
swift test --package-path Packages/CIKit
swift test --package-path Packages/CIKit --filter CIModelsTests
```

Lệnh thứ hai chỉ build `CIShared`, `CIModels` và test của chúng: sửa một model thì không phải build lại
ViewModel. Xem thêm [Chạy unit test trên Windows](test-tren-windows.md).

Hai file test dùng chung với `CIAppTests` (Xcode thêm chúng vào target qua `project.yml`):
`OfflineStoreContract.swift` (cùng một bộ kiểm tra cho mọi `OfflineStore`, `OfflineSwiftDataTests` chạy nó
với SwiftData) và `PrivacyManifest.swift` (cách đọc Privacy Manifest). Chúng chỉ dùng phần `public` của module.

## Đa ngôn ngữ trong module

Code trong module vẫn viết `String(localized: "…")` và `Text("…")` như trong app. Cả hai tìm bản dịch trong
**bundle chính** (`Bundle.main`): khi chạy trong app là `CIApp.app`, trong widget là `CIAppWidget.appex`. Cả
hai đều có `Localizable.xcstrings`, nên chữ trong module được dịch như trước.

Xcode chỉ tự lấy chuỗi từ code **của target** có String Catalog, không lấy từ code của package. 30 chuỗi giờ
chỉ còn nằm trong module được đánh dấu `"extractionState": "manual"` trong
`CIApp/Resources/Localizable.xcstrings`: Xcode giữ nguyên chúng thay vì coi là chuỗi cũ (stale). Thêm chuỗi
mới trong module thì thêm tay vào catalog, cũng với `"extractionState": "manual"`.

## Thêm file mới vào đâu

| File mới | Đặt ở |
| --- | --- |
| View SwiftUI của app, hoặc code cần Keychain, SwiftData, StoreKit, Firebase… | `CIApp/` |
| ViewModel, logic thuần của tính năng | `Packages/CIKit/Sources/CIFeatures/` |
| Kiểu dữ liệu, kể cả thứ widget cần đọc | `Packages/CIKit/Sources/CIModels/` |
| Gọi máy chủ CI | `Packages/CIKit/Sources/CINetworking/` |
| Tên gọi UI test cần biết | `Packages/CIKit/Sources/CIShared/` |
| Giao diện widget hoặc Live Activity | `Packages/CIKit/Sources/CIWidgetUI/` |
| Test của logic | `Packages/CIKit/Tests/<Module>Tests/` (chạy cả trên Windows) |
| Macro mới (Bài 31) | Cài đặt trong `Packages/CIKit/Sources/CIMacrosPlugin/` (thêm vào `providingMacros`), khai báo `public macro` trong `Packages/CIKit/Sources/CIMacros/` |
| Test cần app đã build (Info.plist, SwiftData, StoreKit, vẽ ảnh) | `CIAppTests/` (chỉ CI macOS) |

Không cần sửa `Package.swift` hay `project.yml`: SwiftPM lấy mọi file trong `Sources/<tên module>/`, XcodeGen lấy
mọi file trong `CIApp/`. Kiểu mà app hay widget dùng thì nhớ `public` (và `public init` nếu app tạo nó).

## Được gì, mất gì

**Được:**

- Ranh giới rõ, do trình biên dịch giữ: widget không phụ thuộc `CINetworking` nên không thể vô tình gọi mạng,
  `CIModels` không thấy ViewModel, UI test chỉ thấy `CIShared`. Lỡ import SwiftUI trong `CIFeatures` thì
  `swift test` trên Linux (lint.yml) báo lỗi ngay, vì ở đó không có SwiftUI.
- Build lại ít hơn: sửa một View của app chỉ biên dịch lại module app; sửa `CIModels` mới phải build lại các
  module ở trên. Xcode build song song các module độc lập (`CINetworking` và `CIWidgetUI`).
- Không còn biên dịch cùng một file vào nhiều target (`WidgetShared`, `Shared`), không còn danh sách file
  thủ công trong `Package.swift` ở gốc repo.
- Test theo từng module, chạy riêng được (`--filter CIModelsTests`).

**Mất:**

- Phải nghĩ về `public`/`package` cho từng kiểu, viết `public init` và `: Sendable` tường minh. Giao diện
  public của `CIModels` dài hơn vì app tạo nhiều struct của nó.
- Một tầng cấu hình nữa: `Packages/CIKit/Package.swift` cạnh `project.yml`.
- Lệnh `swift test` phải chỉ đường dẫn package (`--package-path Packages/CIKit`).
- Chuỗi dịch trong module phải thêm tay vào String Catalog (Xcode không tự lấy).
- Với app nhỏ như bài học này, thời gian build có thể chưa nhanh hơn rõ rệt; lợi ích lớn dần khi app và
  nhóm phát triển lớn lên.

## CI kiểm tra bài này thế nào

| Ở đâu | Bắt được gì |
| --- | --- |
| `lint.yml`, job "swift test (logic)" (Linux) | Mọi test trong `Packages/CIKit/Tests/` (như trên Windows). Module lỡ `import SwiftUI` hay import vòng thì không biên dịch được |
| `ci.yml` (macOS), bước build | App, widget, UI test build với đúng các product khai báo trong `project.yml`: thiếu `public`, thiếu `public init`, widget lỡ dùng kiểu của `CINetworking` đều báo lỗi ở đây |
| `ci.yml`, scheme `CIApp` trên Simulator | Chạy lại test của từng module (`- package: CIKit/CIFeaturesTests`…) cùng `CIAppTests`, `CIAppUITests` |
| Ảnh `19-widget-nho`, `20-widget-vua`, `23-live-activity`, `24-dynamic-island` | Vẽ trong `CIAppTests/WidgetSnapshotTests.swift`, `LiveActivitySnapshotTests.swift` bằng view của `CIWidgetUI`: ảnh không đổi so với trước Bài 21 nghĩa là chia module không làm đổi giao diện |

## Giới hạn

- **Windows:** `swift test --package-path Packages/CIKit` chạy được test của mọi module, nhưng `CIWidgetUI` biên
  dịch thành rỗng (không SwiftUI). Lỗi chỉ lộ ra khi build app (thiếu `public`, sai product trong `project.yml`)
  thì **chỉ CI macOS** (hoặc Mac có Xcode) mới thấy.
- Không cần iPhone thật hay tài khoản Apple trả phí cho bài này.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [Package.swift](../Packages/CIKit/Package.swift): sơ đồ module ở đầu file, `dependencies` của từng target, mỗi module một target test.
2. [project.yml](../project.yml): `packages: CIKit`, rồi target nào chọn product nào (app 5 module, widget 3, UI test chỉ `CIShared`).
3. [JobList.swift](../Packages/CIKit/Sources/CIModels/JobList.swift): ví dụ `package`: `CIFeatures` gọi được `JobList.merge`, app thì không.
4. [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift): `public init` viết tay, `package var actionParams`, `: Sendable`.
5. [JobSpotlight.swift](../Packages/CIKit/Sources/CIFeatures/Spotlight/JobSpotlight.swift): logic thuần trong `CIFeatures`, chỉ import Foundation và module ở dưới.
6. [CoreSpotlightIndex.swift](../CIApp/Spotlight/CoreSpotlightIndex.swift): phần ở lại app vì cần framework của Apple, dùng phần `public` của module.
7. [JobSummaryWidgetView.swift](../Packages/CIKit/Sources/CIWidgetUI/JobSummaryWidgetView.swift): `#if canImport(SwiftUI)` bọc cả file.

**Bài tập:**

1. **Làm hỏng `package`.** Trong `Packages/CIKit/Sources/CIModels/JobList.swift`, xoá chữ `package` trước
   `enum JobList` và `static func merge` (thành `internal`). Chạy `swift test --package-path Packages/CIKit`:
   build đỏ ở `CIFeatures/Jobs/JobsViewModel.swift`. Trả lại rồi chạy lại cho xanh.
   Gợi ý: `internal` chỉ thấy trong cùng module; `CIFeatures` là module khác dù cùng package.
2. **Lỗi mà `swift test` không bắt.** Xoá `public` trước `static let domainIdentifier` trong `JobSpotlight.swift`.
   `swift test --package-path Packages/CIKit --filter CIFeaturesTests` vẫn xanh. Đẩy nhánh lên: bước build của `ci.yml` đỏ ở
   `CIApp/Spotlight/CoreSpotlightIndex.swift`.
   Gợi ý: test dùng `@testable import CIFeatures` nên thấy cả phần `internal`; app thì không.
3. **Phá ranh giới.** Thêm `import SwiftUI` vào đầu `Packages/CIKit/Sources/CIFeatures/Jobs/JobSearch.swift`
   rồi chạy `swift test`. Thử thêm `"CIFeatures"` vào `dependencies` của target `CIModels` trong `Package.swift`
   (nhớ trả lại cả hai).
   Gợi ý: lần đầu báo không có module `SwiftUI`; lần hai SwiftPM báo vòng phụ thuộc (cyclic dependency).
4. **Mở rộng.** Thêm vào `Job` (`CIModels/Job.swift`) thuộc tính `public var displayNumber: String?` trả `"#107"`
   khi có `runNumber`, viết test trong `Packages/CIKit/Tests/CIModelsTests/ModelTests.swift` rồi chạy
   `swift test --package-path Packages/CIKit --filter CIModelsTests`. Sau đó dùng nó cho biến `number` trong
   `JobSpotlight.entry`: `JobSpotlightEntryTests` phải vẫn xanh.
   Gợi ý: để ý lệnh `--filter CIModelsTests` không build `CINetworking`, `CIFeatures`.

**Tự kiểm tra:**

1. Vì sao UI test chỉ phụ thuộc `CIShared`, và `CIShared` nên chứa những gì?
2. `public`, `package`, `internal` khác nhau ở đâu? Cho một ví dụ mỗi loại trong repo.
3. Vì sao kiểu `public` phải ghi `: Sendable` và `public init` tường minh?
4. Vì sao `CIAppTests` không khai báo module nào của CIKit trong `project.yml` (trừ `CISnapshot`)?
5. Widget không phụ thuộc `CINetworking`: điều đó bảo đảm gì?

<details>
<summary>Gợi ý trả lời</summary>

1. UI test chạy app ở tiến trình khác, chỉ cần tên tham số khởi động và accessibility identifier; module nhỏ thì kéo theo ít code.
2. `public`: mọi module (`Job`); `package`: chỉ module trong CIKit (`JobList`); `internal`: chỉ trong module (`TrustDelegate`).
3. Swift không suy ra `Sendable` và không tạo init `public` cho kiểu dùng ngoài module.
4. Bundle test chạy trong tiến trình app, lấy code module từ app; liên kết thêm thì mỗi kiểu có hai bản.
5. Trình biên dịch không cho widget gọi mạng: `HTTPCIClient` không nằm trong widget.

</details>
