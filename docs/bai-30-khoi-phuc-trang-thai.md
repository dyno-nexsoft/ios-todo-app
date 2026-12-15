# Bài 30: Khôi phục trạng thái và Handoff

[← Bài 29](bai-29-toi-uu-theo-so-do.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 31 →](bai-31-swift-macro.md)

Hai việc giúp người dùng **quay lại đúng chỗ đang làm**:

| Việc | Người dùng thấy | API |
| --- | --- | --- |
| **Khôi phục trạng thái** | Đang xem job #105 ở tab Job, ô tìm kiếm có chữ "test". Chuyển sang app khác một lúc lâu, iOS tắt app để lấy bộ nhớ. Mở lại: vẫn job #105, vẫn chữ "test", không phải bắt đầu từ danh sách | `@SceneStorage`, route `Codable` |
| **Handoff** | Đang xem job #105 trên iPhone. Trên iPad (cùng Apple ID) có biểu tượng app CI ở Dock hoặc màn hình đa nhiệm; chạm vào là iPad mở đúng job #105 | `NSUserActivity`, `.userActivity`, `.onContinueUserActivity` |

Cả hai chạy được với Apple ID miễn phí. Handoff giữa hai máy thật thì CI không kiểm được (xem [Giới hạn](#test-trên-ci-và-giới-hạn)).

## Vòng đời của cửa sổ (scene)

iOS gọi mỗi cửa sổ của app là một **scene**. iPhone chỉ có một; iPad cho mở nhiều cửa sổ của cùng app cạnh nhau (Split View, Stage Manager). SwiftUI báo trạng thái của cửa sổ qua `@Environment(\.scenePhase)`:

```
mở app ──► .active ──(kéo Trung tâm thông báo xuống)──► .inactive ──(về màn hình chính)──► .background
                                                                                              │
                              iOS cần bộ nhớ, hoặc app ở nền lâu ─────────────────────────────┤
                                                                                              ▼
                                                                                 app bị tắt (không báo trước)
```

Điểm quan trọng: **app ở nền có thể bị tắt bất cứ lúc nào mà không được báo**. Lúc vào `.background` là cơ hội cuối để lưu. Người dùng không biết app đã bị tắt; với họ, mở lại mà mất chỗ đang xem là app "quên".

Vì vậy khi cửa sổ vào nền, iOS chụp ảnh màn hình (ảnh hiện trong màn hình đa nhiệm) và **lưu kèm trạng thái của cửa sổ**. Lần mở sau, nếu chính iOS đã tắt app, nó trả lại trạng thái đó.

Hai trường hợp iOS **không** trả lại:

- Người dùng **vuốt app khỏi màn hình đa nhiệm**: iOS coi là "tôi muốn đóng hẳn", bỏ trạng thái của cửa sổ.
- Người dùng đóng một cửa sổ trên iPad: trạng thái của cửa sổ đó mất theo.

Tài liệu của Apple ("Restoring your app's state with SwiftUI") dặn: khi thử khôi phục trạng thái, đừng vuốt tắt app; hãy đưa app vào nền rồi dừng nó từ Xcode.

## `@SceneStorage`, `@AppStorage` và SwiftData

| | `@SceneStorage` | `@AppStorage` | SwiftData (Bài 15) |
| --- | --- | --- | --- |
| Thuộc về | **Một cửa sổ** | Cả app (mọi cửa sổ) | Cả app |
| Lưu ở | Cùng ảnh chụp của cửa sổ, do iOS giữ | UserDefaults | File cơ sở dữ liệu |
| Mất khi | Vuốt tắt app, đóng cửa sổ, xoá app | Xoá app | Xoá app (hoặc app tự xoá) |
| Kiểu lưu được | `String`, `Int`, `Double`, `Bool`, `URL`, `Data`, enum có `rawValue` là `String`/`Int` | Như bên trái | Model `@Model` bất kỳ |
| Dùng cho | **Đang ở đâu**: tab, job đang mở, chữ đang gõ | **Lựa chọn của người dùng**: giao diện sáng/tối, công tắc thông báo | **Dữ liệu**: job, log đã tải |
| Trong app | Tab, đường dẫn của tab Job, ô tìm kiếm | `AppAppearance`, "Báo khi job xong", "Khoá bằng Face ID" | Danh sách job và log xem offline |

Hỏi một câu để chọn: "Nếu người dùng mở hai cửa sổ, hai cửa sổ có được khác nhau không?" Có → `@SceneStorage`. Không, và là lựa chọn của người dùng → `@AppStorage`. Là dữ liệu → SwiftData.

Apple cũng dặn chỉ để dữ liệu **nhỏ** trong `@SceneStorage`. Vì vậy app chỉ lưu id của job, không lưu cả `Job`.

## Mỗi cửa sổ một router

Trước bài này `AppRouter` (tab và job đang mở, xem [Thông báo và deep link](bai-09-thong-bao-va-deep-link.md)) được tạo **một lần cho cả app** trong `CIApp.swift`. Trên iPad hai cửa sổ dùng chung một router: chọn tab Build ở cửa sổ này thì cửa sổ kia cũng nhảy sang Build, và hai cửa sổ không thể có hai trạng thái lưu khác nhau.

Từ Bài 30, `CIApp/App/SceneRoot.swift` là gốc của **mỗi** cửa sổ:

```swift
WindowGroup {
    SceneRoot()          // mỗi cửa sổ một SceneRoot
        .environment(store)   // dùng chung: máy chủ đang kết nối, khoá Face ID…
}

struct SceneRoot: View {
    @State private var router = AppRouter(...)                          // riêng cửa sổ này
    @SceneStorage(SceneRestoration.storageKey) private var savedState = ""   // riêng cửa sổ này

    var body: some View {
        RootView()
            .environment(router)
            .onAppear { restoreOnce(); receiveExternalLinks() }
            .onChange(of: currentState) { _, state in savedState = SceneRestoration.encode(state) }
    }
}
```

- Mọi View bên dưới vẫn đọc `@Environment(AppRouter.self)` như cũ, không phải sửa gì.
- Ô tìm kiếm có `@SceneStorage` riêng ngay trong `JobsView`, nơi giữ ViewModel của danh sách.
- **Link không đi qua View** (bấm thông báo, App Intent) trước đây gọi thẳng router của app. Nay chúng đi qua `IntentNavigator`: cửa sổ nào vừa được dùng (`scenePhase == .active`) thì đăng ký router của nó, link mở ở cửa sổ đó. Bấm thông báo lúc app chưa có cửa sổ nào (app đang tắt) thì link được giữ lại tới khi cửa sổ đầu tiên hiện ra.
- Link đi qua View (`onOpenURL`, `onContinueUserActivity`) thì SwiftUI tự đưa tới đúng cửa sổ.

## Lưu cái gì: route `Codable`

### Vì sao không dùng `NavigationPath.CodableRepresentation`

SwiftUI có sẵn cách lưu ngăn xếp: `NavigationPath` (mảng chứa phần tử đủ loại kiểu) có thuộc tính `codable`, đổi được thành JSON và dựng lại bằng `NavigationPath(_:)`. App không dùng nó vì:

1. Tab Job đã dùng **mảng có kiểu** `[AppRouter.JobsRoute]` từ Bài 9 (deep link gán thẳng mảng mới), không phải `NavigationPath`.
2. `codable` trả `nil` nếu **một** phần tử bất kỳ không `Codable`. `JobsRoute.job(Job)` giữ cả một `Job`: muốn lưu thì phải lưu cả job, đúng thứ không nên lưu (dữ liệu cũ, to).
3. Bản lưu của `NavigationPath` là hộp đen: ghi tên kiểu của từng phần tử, đổi tên hay bỏ một kiểu ở bản app sau thì `NavigationPath(_:)` báo lỗi khi đọc, cả ngăn xếp mất, và app không biết lọc bỏ riêng phần hỏng.

Vì vậy app tự định nghĩa bản lưu nhỏ, có kiểu rõ ràng (`Packages/CIKit/Sources/CIFeatures/Restoration/SceneRestoration.swift`):

```swift
public struct SceneState: Codable, Equatable, Sendable {
    public var version: Int       // phiên bản định dạng, xem bên dưới
    public var tab: String        // "jobs", "build"… (chuỗi, không phải enum)
    public var jobIDs: [String]   // chỉ id, job cuối là màn đang thấy
    public var server: String?    // DẤU của máy chủ, không phải địa chỉ
}
```

Bản lưu khi đang xem job #105 với máy chủ dữ liệu mẫu (`server` là dấu của chuỗi `"demo"`):

```json
{"jobIDs":["j-demo-105"],"server":"a5e41b674276d396","tab":"jobs","version":1}
```

- `.job(Job)` (chạm vào dòng, có sẵn dữ liệu) được lưu thành id, khôi phục thành `.jobID(id)`: màn chi tiết tự tải bản mới từ máy chủ, như khi mở từ deep link. Job đang chạy lúc lưu thì giờ hiện đúng trạng thái đã xong.
- `@SceneStorage` không lưu được struct, nên app đổi `SceneState` thành chuỗi JSON (`SceneRestoration.encode`), khoá xếp theo thứ tự cố định để cùng trạng thái luôn ra cùng chuỗi.
- `server` là **dấu** của máy chủ (FNV-1a 64 bit của địa chỉ, 16 chữ số hex): đủ để biết "cùng máy chủ không", không ghi địa chỉ nguyên văn. Không dùng `hashValue` vì Swift đổi hạt giống của `Hasher` mỗi lần chạy app. Đây không phải mã hoá; API key thì không bao giờ có trong bản lưu.

### Phiên bản dữ liệu

Bản lưu nằm trên máy người dùng **qua nhiều lần cập nhật app**. Người dùng cập nhật lúc app đang ở nền: bản app mới đọc bản lưu do bản cũ ghi. Hiếm hơn, người dùng cài lại bản cũ (TestFlight) và bản cũ đọc bản lưu của bản mới.

```swift
public static func decode(_ text: String) -> SceneState? {
    struct Header: Decodable { let version: Int }
    guard let header = try? decoder.decode(Header.self, from: data) else { return nil }
    switch header.version {
    case SceneState.currentVersion: return try? decoder.decode(SceneState.self, from: data)
    // Khi có phiên bản 2: thêm `case 1:` đọc kiểu cũ rồi đổi sang kiểu mới
    default: return nil   // bản mới hơn hoặc số lạ: không đoán
    }
}
```

Unit test `readsVersionOneWrittenByHand` đọc một chuỗi phiên bản 1 **viết tay**: ai đổi `SceneState` mà làm bản cũ không đọc được nữa thì test đỏ.

### Dữ liệu cũ không còn hợp lệ

Mọi thứ đọc từ bản lưu đều coi là không đáng tin. Gặp gì lạ thì bỏ qua phần đó, mở app như bình thường, **không bao giờ dừng app**:

| Trường hợp | App làm gì |
| --- | --- |
| Chưa lưu lần nào (chuỗi rỗng), JSON hỏng, sai kiểu | Bỏ qua, mở tab Job, danh sách |
| Phiên bản lạ (bản app mới hơn ghi) | Bỏ qua cả bản lưu |
| Tên tab lạ (bản app sau bỏ một tab) | Giữ tab mặc định, job vẫn mở lại được |
| Máy chủ khác (người dùng đổi máy chủ, có khi ở cửa sổ khác) | Giữ tab, **không** mở job của máy chủ cũ |
| Id job rỗng, dài quá 200 ký tự, có ký tự điều khiển; hơn 10 màn | Bỏ id đó (hoặc cả ngăn xếp) |
| Chữ tìm kiếm dài bất thường | Chỉ lấy 200 ký tự đầu (`SceneRestoration.maximumSearchLength`, test `searchTextIsLimited`) |
| Job đã bị xoá trên máy chủ | Màn chi tiết tải job, máy chủ trả 404 hoặc 410 (`SceneRestoration.isMissingJob`) → lặng lẽ về danh sách (`AppRouter.discardRestoredJob`) |
| Mất mạng lúc mở lại | Giữ màn lỗi với nút Thử lại: job có thể vẫn còn |

Job bị xoá chỉ được "lặng lẽ bỏ" khi nó được **mở lại từ bản lưu** (`AppRouter.restoredJobIDs`). Job người dùng tự mở, hay mở từ deep link, mà không còn thì vẫn hiện "Không mở được job": người dùng vừa bấm vào, họ cần biết vì sao không mở được.

### Link thắng trạng thái cũ

App có thể được mở **bằng** một link: bấm thông báo, chạm kết quả Spotlight, nhận Handoff. Khi đó người dùng muốn tới chỗ link chỉ, không phải chỗ cũ. Link có thể tới trước hoặc sau lúc cửa sổ khôi phục (SwiftUI không hứa thứ tự), nên:

- `AppRouter.open` ghi `hasOpenedLink = true`; `restore` thấy cờ này thì không làm gì.
- Link tới sau lúc khôi phục thì `open` thay luôn ngăn xếp vừa khôi phục, như mọi lần mở link.

## Handoff với `NSUserActivity`

### Quảng bá (máy đang xem job)

```swift
// JobDetailView.swift
.userActivity(JobHandoff.activityType, isActive: lock?.hidesContent != true) { activity in
    JobActivity.configure(activity, job: job)
}
```

- `.userActivity` (iOS 14): SwiftUI tạo `NSUserActivity`, gọi closure để điền nội dung, đặt nó làm "việc đang làm" của cửa sổ. Chỉ màn **đang thấy** được quảng bá; rời màn chi tiết là ngừng.
- `isActive`: app đang bị màn khoá Face ID (Bài 10) che thì không quảng bá.
- `JobActivity.configure` (`CIApp/Handoff/JobActivity.swift`):

  | Thuộc tính | Giá trị | Vì sao |
  | --- | --- | --- |
  | `title` | `#105 · Chạy test` | Giống tiêu đề kết quả Spotlight |
  | `userInfo` | `["jobID": "j-demo-105", "version": 1]` | Đi sang máy khác: **chỉ** id job và phiên bản |
  | `requiredUserInfoKeys` | `jobID`, `version` | Thiếu khoá nào thì iOS không gửi |
  | `isEligibleForHandoff` | `true` | |
  | `isEligibleForSearch` | `false` | Spotlight đã có chỉ mục riêng (Bài 23); bật thì mỗi job xem qua hiện hai lần khi tìm |
  | `isEligibleForPrediction` | `false` | Không gợi ý qua Siri |

**Không bao giờ** đưa API key, địa chỉ máy chủ, log hay tên người tạo job vào `userInfo`: activity đi qua Bluetooth và iCloud sang máy khác, và hệ thống có thể giữ nó. Hệ quả: máy nhận phải đang kết nối **cùng máy chủ** thì mới mở được job. Kết nối máy chủ khác thì màn chi tiết báo không tìm thấy job; app không tự kết nối theo activity vì như vậy activity phải mang địa chỉ (và có khi cả API key).

### Khai báo

`Config/CIApp-Info.plist`:

```xml
<key>NSUserActivityTypes</key>
<array>
    <string>$(APP_BUNDLE_ID).view-job</string>
</array>
```

Khi build, Xcode thay `$(APP_BUNDLE_ID)` bằng Bundle ID đặt trong `project.yml`, ra `io.github.dynonexsoft.ciapp.view-job`: trùng `JobHandoff.activityType` (`AppIdentifiers.viewJobActivity`). Thiếu khoá này thì máy kia không biết app nào mở được activity, biểu tượng Handoff không hiện. Unit test `HandoffActivityTests.infoPlistDeclaresActivityType` (CI) đọc Info.plist của app đã build để chắc khoá có mặt. Loại activity của kết quả Spotlight (`CSSearchableItemActionType`) là loại của hệ thống, không ghi vào danh sách này (giữ như Bài 23).

### Nhận (máy kia), gộp với Spotlight

```swift
// RootView.swift
.onContinueUserActivity(JobSpotlight.openActivityType) { openActivity($0) }   // kết quả Spotlight (Bài 23)
.onContinueUserActivity(JobHandoff.activityType) { openActivity($0) }         // Handoff (Bài 30)

private func openActivity(_ activity: NSUserActivity) {
    guard let link = JobActivity.deepLink(from: activity) else { return }
    router.open(link, isConnected: store.isConnected)
}
```

`onContinueUserActivity` nhận **một** loại activity, nên có hai dòng, nhưng cả hai đi qua một hàm. `JobActivity.deepLink(from:)` thử Handoff trước (`JobHandoff.deepLink`: đúng loại, đúng phiên bản, id hợp lệ), rồi tới Spotlight (`JobSpotlight.deepLink`). Kết quả là `DeepLink.job(id:)`, rồi `AppRouter.open`: cùng đường với link `ciapp://job/…`, thông báo, Live Activity, widget.

### Mọi đường vào app

| Từ đâu | Nhận bằng | Thành | Rồi |
| --- | --- | --- | --- |
| Link `ciapp://job/j-demo-105` (Safari, Ghi chú, widget, Live Activity) | `onOpenURL` | `DeepLink(url:)` | `AppRouter.open` |
| Bấm thông báo | `JobNotificationDelegate` → `IntentNavigator` | `DeepLink` trong `userInfo["link"]` | `AppRouter.open` của cửa sổ đang dùng |
| App Intent (Siri, Phím tắt, control) | `IntentNavigator` | `DeepLink` | như trên |
| Kết quả Spotlight | `onContinueUserActivity(CSSearchableItemActionType)` | `JobActivity.deepLink` | `AppRouter.open` |
| Handoff | `onContinueUserActivity(JobHandoff.activityType)` | `JobActivity.deepLink` | `AppRouter.open` |
| iOS mở lại app đã tắt ở nền | `@SceneStorage` | `SceneRestoration.restored` | `AppRouter.restore` (link thắng) |

Phần thuần (đọc, kiểm tra, đổi thành `DeepLink`) nằm trong module `CIFeatures` và có unit test chạy trên Windows; chỉ phần đụng `NSUserActivity` (không có trong Foundation của Windows) nằm trong target app.

### Handoff thật cần gì

- Hai thiết bị đăng nhập **cùng Apple ID**, bật Bluetooth và Wi-Fi, ở gần nhau, bật Handoff trong Cài đặt → Cài đặt chung (mục AirPlay; tên mục đổi tuỳ bản iOS).
- App cài trên cả hai, và hai bản do **cùng một nhóm nhà phát triển** (Team ID) ký: Handoff chỉ chuyển activity giữa các app cùng Team ID. Cài cả hai bằng cùng Apple ID miễn phí (Sideloadly) thì cùng "Personal Team", nhưng chưa thử được: chưa có hai máy.
- Simulator **không** gửi hay nhận Handoff với máy khác, và CI chỉ có một Simulator.

## Test trên CI và giới hạn

| Test | Chạy ở đâu | Kiểm tra |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/StateRestorationTests.swift` | Windows (`swift test`) và CI | Ghi/đọc bản lưu, bản lưu phiên bản 1 viết tay, dữ liệu hỏng, phiên bản lạ, khoá lạ; tab lạ, máy chủ khác, id hỏng, ngăn xếp quá dài; dấu máy chủ (giá trị chuẩn của FNV-1a); router lưu id, khôi phục, link thắng (tới trước và tới sau), bỏ job đã xoá, 404 khác mất mạng; `userInfo` của Handoff chỉ có id và phiên bản, `userInfo` hỏng hay khác phiên bản bị bỏ qua |
| `CIAppTests/HandoffActivityTests.swift` | CI | `NSUserActivity` màn chi tiết quảng bá → đúng job; không có khoá nào khác; Spotlight đi cùng đường; loại lạ bị bỏ; Info.plist có `NSUserActivityTypes` |
| `CIAppUITests/StateRestorationTests.swift` | CI (máy `flows`) | Mở với bản lưu giả lập: khôi phục job #105 (ảnh `42-khoi-phuc-trang-thai`), job đã xoá về danh sách, máy chủ khác chỉ giữ tab Máy chủ, bản lưu hỏng hay của bản app mới hơn mở app bình thường. Nhận Handoff của job #105 khi đang ở tab Cài đặt (ảnh `43-handoff`). Thử đường thật: về màn hình chính, `terminate()`, mở lại |

**Vì sao UI test dùng bản lưu giả lập**: `@SceneStorage` do iOS ghi và trả lại, test không đặt trước được. XCTest cũng không có cách ép iOS "tắt app vì thiếu bộ nhớ". `XCUIApplication.terminate()` gần với "dừng từ Xcode" mà Apple khuyên, nhưng tài liệu không hứa nó được tính như vậy (có người báo trên iOS 16.4, 17 nó chỉ tạm dừng app). Vì thế:

- Các test chính mở app với `-ui-test-saved-scene <tên>` (`LaunchArgument.savedScene`, `SavedSceneFixture`): app lấy bản lưu dựng sẵn (`SceneRestoration.fixture`) thay cho bản iOS giữ, rồi đi qua **đúng** đường khôi phục của app. Kết quả ổn định, và thử được cả những trường hợp khó tạo bằng tay.
- `testSystemRestoreAfterTerminate` thử đường thật: mở job #106, về màn hình chính, chờ 3 giây, `terminate()`, mở lại. Có khôi phục thì đạt và chụp ảnh `44-khoi-phuc-sau-terminate`; không có thì test **skip** kèm lý do (đó là hành vi của iOS, không phải lỗi của app). Kết quả CI cho biết `terminate()` trên Simulator iOS 26 được tính là kiểu nào.
- **UI test khác không đọc, không ghi `@SceneStorage`** (`AppEnvironment.restoresSceneState`): iOS giữ bản lưu giữa các lần mở app trên cùng Simulator, nên một test để app ở màn chi tiết job sẽ làm test sau mở ra màn đó thay vì danh sách. Chỉ test xin (`-ui-test-restore-state` hoặc `-ui-test-saved-scene`) mới bật. Người dùng thật thì luôn bật.
- Handoff: test mở app với `-ui-test-handoff-job j-demo-105`; app dựng đúng `NSUserActivity` máy kia gửi sang (`JobActivity.handoffActivity`) rồi đưa vào cùng hàm `openActivity` của `.onContinueUserActivity`. Test chứng minh đường **nhận**, không chứng minh iOS chuyển activity giữa hai máy.

## Thử bằng Xcode và iPhone (khi có Mac)

**Khôi phục trạng thái** (Simulator hoặc iPhone):

1. Chạy app từ Xcode, mở tab Job, gõ "test" vào ô tìm kiếm, mở một job.
2. Về màn hình chính (Cmd+Shift+H trên Simulator). Chờ vài giây.
3. Bấm nút Stop (■) trong Xcode. **Không** vuốt app khỏi màn hình đa nhiệm.
4. Mở app lại từ màn hình chính: vẫn job đó, quay lại danh sách thì ô tìm kiếm vẫn có "test".
5. Làm lại, nhưng ở bước 3 vuốt tắt app: mở lại là danh sách, ô tìm kiếm trống. Đó là đúng ý iOS.

Trên iPhone không có Xcode: mở nhiều app nặng (game, camera quay 4K) cho iOS tắt app CI ở nền, rồi mở lại.

**Nhiều cửa sổ trên iPad**: mở app, kéo biểu tượng app từ Dock ra cạnh màn hình để có cửa sổ thứ hai. Mỗi cửa sổ chọn tab, job khác nhau; dừng từ Xcode rồi mở lại: mỗi cửa sổ về đúng chỗ của nó.

**Handoff**: hai máy cùng Apple ID, cài app trên cả hai, cùng kết nối máy chủ dữ liệu mẫu. Mở job #105 trên iPhone. Trên iPad, mở màn hình đa nhiệm (hoặc Dock) và chạm biểu tượng CI có huy hiệu Handoff: iPad mở job #105. Xem log trong Console.app, lọc subsystem `io.github.dynonexsoft.ciapp`, category `scene`.

## File

| File | Nội dung |
| --- | --- |
| `Packages/CIKit/Sources/CIFeatures/Restoration/SceneRestoration.swift` | `SceneState`, ghi/đọc/kiểm tra bản lưu, phiên bản, dấu máy chủ, `AppRouter.sceneState`/`restore`/`discardRestoredJob`, bản lưu giả lập cho UI test |
| `Packages/CIKit/Sources/CIFeatures/Restoration/JobHandoff.swift` | Loại activity, `userInfo` ↔ deep link, tiêu đề |
| `Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift` | `hasOpenedLink`, `restoredJobIDs` |
| `CIApp/App/SceneRoot.swift` | Gốc của mỗi cửa sổ: router riêng, `@SceneStorage`, nhận link từ thông báo và App Intent |
| `CIApp/Handoff/JobActivity.swift` | Điền `NSUserActivity`, đường mở chung cho Handoff và Spotlight |
| `CIApp/Features/JobDetail/JobDetailView.swift` | `.userActivity` |
| `CIApp/Features/JobDetail/JobLoaderView.swift` | Job khôi phục không còn (404) → về danh sách |
| `CIApp/Features/Jobs/JobsView.swift` | `@SceneStorage` của ô tìm kiếm |
| `CIApp/App/RootView.swift` | `.onContinueUserActivity` cho Spotlight và Handoff |
| `Config/CIApp-Info.plist` | `NSUserActivityTypes` |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [SceneRestoration.swift](../Packages/CIKit/Sources/CIFeatures/Restoration/SceneRestoration.swift): `SceneState`, `decode` đọc `version` trước, `restored(from:currentServer:)` lọc dữ liệu lạ, `serverFingerprint`, `fixture`.
2. [StateRestorationTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/StateRestorationTests.swift): `readsVersionOneWrittenByHand`, `ignoresBrokenData`, `linkOpenedBeforeRestoreWins`, `uiTestFixtures`.
3. [SceneRoot.swift](../CIApp/App/SceneRoot.swift): mỗi cửa sổ một `AppRouter` và một `@SceneStorage`; khôi phục một lần, lưu mỗi khi trạng thái đổi.
4. [AppRouter.swift](../Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift): `hasOpenedLink`, `restoredJobIDs`, vì sao link thắng bản lưu.
5. [JobHandoff.swift](../Packages/CIKit/Sources/CIFeatures/Restoration/JobHandoff.swift) rồi [JobActivity.swift](../CIApp/Handoff/JobActivity.swift): `userInfo` chỉ có id và phiên bản; một đường mở chung cho Handoff và Spotlight.
6. [StateRestorationTests.swift (UI test)](../CIAppUITests/StateRestorationTests.swift): bản lưu giả lập, `testHandoffOpensJob`, `testSystemRestoreAfterTerminate` (ảnh 42–44).

**Bài tập:**

1. *Phá tương thích với bản cũ.* Thêm vào `SceneState` một trường không optional `public var searchText: String` (tham
   số `init` có mặc định `searchText: String = ""` để code cũ vẫn biên dịch) mà không đổi `currentVersion`. Chạy `swift test --package-path Packages/CIKit --filter "SceneStateCoding|SceneRestored|RouterRestoration"`: test nào đỏ? Hoàn tác.
   Gợi ý: bản lưu phiên bản 1 viết tay không có khoá này. Hai cách đúng: trường optional, hoặc tăng phiên bản và thêm
   `case 1:` trong `decode`.
2. *Dùng `hashValue` cho dấu máy chủ.* Trong `serverFingerprint`, thay vòng FNV-1a bằng
   `String(UInt64(bitPattern: Int64(identity.hashValue)), radix: 16)`. Chạy `swift test --package-path Packages/CIKit --filter ServerFingerprint` (lệnh của bài tập 1 không chạy suite này). Hoàn tác.
   Gợi ý: `matchesPublishedFNV1aValues` đỏ; chạy hai lần sẽ thấy giá trị đổi giữa các lần, đúng lý do bài này không dùng `hashValue`.
3. *Một thay đổi, hai tầng test.* Trong `SceneRestoration.fixture`, đổi `.openJob` từ `"j-demo-105"` sang `"j-demo-106"`.
   Chạy `swift test` trước: test nào đỏ? Nếu sửa cả unit test cho xanh rồi đẩy nhánh lên, test nào trên CI (máy `flows`)
   sẽ đỏ, và ảnh 42 đổi gì? Hoàn tác.
   Gợi ý: `uiTestFixtures` trên Windows; `testRestoresOpenJob` trên CI chờ thanh điều hướng `"#105"`.
4. *Mở rộng: ngăn xếp quá dài.* Hiện hơn 10 màn thì bỏ cả ngăn xếp. Đổi `restored(from:currentServer:)` để giữ 10 job
   **cuối** (màn đang thấy nằm cuối mảng), rồi sửa `tooManyJobsAreDropped` theo hành vi mới.
   Gợi ý: `Array(jobIDs.suffix(maximumPathLength))`; test mới nên kiểm tra job cuối vẫn là `"j-11"`.

**Tự kiểm tra:**

1. Khi nào iOS trả lại `@SceneStorage`, khi nào không? Vì sao không thử bằng cách vuốt tắt app?
2. Chọn `@SceneStorage`, `@AppStorage` hay SwiftData bằng câu hỏi nào?
3. Vì sao app tự định nghĩa `SceneState` thay vì lưu `NavigationPath.codable`?
4. Vì sao bản lưu có `version`, và `decode` làm gì khi gặp phiên bản lớn hơn?
5. Vì sao `userInfo` của Handoff không chứa địa chỉ máy chủ? Hệ quả cho máy nhận là gì?
