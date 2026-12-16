# Bài 18: Giao diện iPad với NavigationSplitView

[← Bài 17](bai-17-tim-kiem-va-chia-se.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 19 →](bai-19-animation-va-haptics.md)

Từ Bài 18 app chạy cả trên iPad. Tab **Job** trên màn hình rộng chia hai cột: danh sách job bên trái,
chi tiết job bên phải. Trên iPhone mọi thứ giữ nguyên như trước.

Trước bài này app chỉ khai báo iPhone: trên iPad nó chạy trong khung iPhone phóng to, bỏ phí gần hết màn hình.
Màn hình lớn hợp với kiểu "danh sách – chi tiết": chọn job bên trái, đọc chi tiết bên phải mà không mất
danh sách. Bài này cũng là ví dụ về giao diện **thích nghi** theo chỗ trống (size class), không theo loại máy.

| Màn hình | Tab Job | Các tab khác |
| --- | --- | --- |
| iPhone, iPad chia đôi màn hình với cửa sổ hẹp | `NavigationStack`: chạm vào job thì đẩy màn chi tiết vào (như cũ) | như cũ |
| iPad toàn màn hình (dọc hoặc ngang), cửa sổ rộng | `NavigationSplitView`: danh sách và chi tiết nằm cạnh nhau | nội dung thu vào giữa, rộng tối đa khoảng 700 điểm |

## Size class: "rộng" hay "hẹp"

SwiftUI không cho biết "đây là iPad". Nó cho biết **size class**, tức chiều ngang đang có được xếp
vào loại nào:

- `.compact` (hẹp): iPhone dựng dọc, iPad khi chia đôi màn hình mà cửa sổ app hẹp.
- `.regular` (rộng): iPad toàn màn hình, dọc hay ngang đều vậy; cửa sổ iPad đủ rộng.

```swift
@Environment(\.horizontalSizeClass) private var horizontalSizeClass
```

Dùng size class thay cho "là iPad hay không" vì cùng một chiếc iPad có thể lúc rộng lúc hẹp
(chia đôi màn hình, Stage Manager kéo cỡ cửa sổ). Size class đổi thì SwiftUI vẽ lại View.

## NavigationSplitView

```swift
NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: compactColumn) {
    List(selection: selection) { ... NavigationLink(value: job.id) { JobRow(job: job) } ... }
} detail: {
    NavigationStack { JobDetailView(...) }   // hoặc "Chọn một job"
}
.navigationSplitViewStyle(.balanced)
```

Theo tài liệu của Apple:

- **Cột trái (`sidebar`)** là `List(selection:)`. Dòng là `NavigationLink(value:)` cùng kiểu với
  `selection` (ở đây là `String`, id của job). Chạm vào dòng thì List ghi giá trị vào `selection`:
  "the list updates the selection value". Không cần `navigationDestination` cho cột trái.
- **Cột phải (`detail`)** có `NavigationStack` riêng. "Xem log" và job vừa chạy lại được đẩy vào
  trong cột này, danh sách bên trái đứng yên.
- **`columnVisibility`** điều khiển cột trái hiện hay ẩn. App bắt đầu bằng `.all` (hiện cả hai cột)
  và kiểu `.balanced` (hai cột đặt cạnh nhau). Mặc định (`.automatic`), iPad dựng dọc giấu danh sách đi,
  chỉ còn màn "Chọn một job" trống trơn. Người dùng bấm nút ẩn/hiện cột thì SwiftUI tự ghi giá trị mới.
- **`navigationSplitViewColumnWidth(min:ideal:max:)`** đặt độ rộng cột trái. `min` phải nhỏ hơn độ rộng iOS dành
  cho cột trái khi iPad **dựng dọc** (khoảng 305 điểm trên iPad mini với iOS 27): từng đặt `min: 320` thì iOS 27 bỏ
  kiểu `.balanced`, cho danh sách đè lên chi tiết kèm lớp mờ, và vì `columnVisibility = .all` nên chọn job xong
  danh sách vẫn che chi tiết. App dùng `min: 240, ideal: 360`: nằm ngang (và iPhone Duo mở ra) thì cột rộng 360, dọc thì iOS thu lại.
  UI test của CI chỉ chụp iPad nằm ngang, nên lỗi này phải thử bằng tay trên iPad dựng dọc.
- **Cột phải cũng cần `navigationSplitViewColumnWidth`** (app dùng `min: 320, ideal: 600`). iPhone Duo mở ra mà cầm dọc
  thì màn trong chỉ rộng khoảng 670 điểm, hẹp hơn iPad mini dựng dọc (744). Ở độ rộng đó, cột phải không khai báo độ rộng
  thì iOS 27 bỏ kiểu `.balanced` dù cột trái nhỏ đến đâu (đã thử `ideal` 280): danh sách thành lớp phủ đè lên chi tiết.
  Khai báo `min` cho cột phải thì iOS biết hai cột vừa màn hình và đặt cạnh nhau. Lỗi này chỉ thấy trên Duo mở ra
  cầm dọc (`set_posture open` rồi xoay), UI test không bắt được.
- **`preferredCompactColumn`** (iOS 17) chọn cột nằm trên cùng khi split view **thu lại** thành một
  ngăn xếp (màn hình hẹp). Bấm "Quay lại" thì SwiftUI ghi `.sidebar` vào binding này.
- **Chưa chọn job**: cột phải hiện `ContentUnavailableView` "Chọn một job".
- **Dòng đang chọn** được tô nền màu nhấn đặc. SwiftUI báo điều đó qua `@Environment(\.backgroundProminence)`
  (`.increased`): chữ màu mặc định tự thành trắng, nhưng màu tự đặt (`.dangerText`, `.secondaryText`) thì không,
  chữ đỏ và xám trên nền xanh gần như không đọc được. `JobRowStyle.style(_:prominence:secondary:)` trong
  [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift) đổi sang màu phân cấp của hệ thống (`.primary`,
  `.secondary`) khi dòng được chọn, như dòng được chọn trong Mail.

## Vì sao iPhone vẫn dùng NavigationStack

`NavigationSplitView` tự thu thành ngăn xếp trên iPhone, nên dùng nó cho cả hai được. App vẫn giữ
`NavigationStack` cho màn hình hẹp vì:

1. **Không đổi gì trên iPhone**: CI chỉ có iPhone Simulator. Mọi UI test, ảnh chụp, kiểm tra trợ năng
   đã có chạy đúng code cũ, không phải đoán split view thu lại có giống hệt hay không (nút Quay lại,
   thanh tiêu đề, ô tìm kiếm).
2. **Đổi cỡ cửa sổ không mất job đang xem**: hai kiểu đều đọc và ghi cùng **`AppRouter.jobsPath`**
   (một nguồn sự thật). iPad đang xem job 107 rồi chia đôi màn hình: View đổi sang NavigationStack và
   vẫn mở job 107.

Code split view vẫn được CI chạy trên iPhone: UI test mở app với `LaunchArgument.splitView`, tab Job
dùng split view kể cả trên màn hình hẹp (xem [Test](#test)).

## Job đang chọn = `AppRouter.jobsPath`

Logic chọn job nằm trong `AppRouter` (không import SwiftUI, test được trên Windows):

```swift
var selectedJobID: String? { jobsPath.last?.jobID }   // dòng được tô sáng ở cột trái

func selectJob(id: String?, in jobs: [Job])           // chạm vào dòng
//  nil            → jobsPath = []              (cột phải: "Chọn một job")
//  job đã tải     → jobsPath = [.job(job)]     (mở thẳng bằng dữ liệu sẵn có)
//  job chưa tải   → jobsPath = [.jobID(id)]    (màn chi tiết tự tải, như deep link)
//  job đang mở    → giữ nguyên                 (màn chi tiết không bị dựng lại)
```

JobsView chỉ nối `List(selection:)` vào hai hàm này bằng `Binding(get:set:)`. Vì thế mọi đường mở job
từ ngoài vào, vốn đều gọi `router.open(.job(id:))`, chạy y như trên iPhone mà không phải sửa gì:

- deep link `ciapp://job/<id>` (`onOpenURL` trong RootView);
- bấm vào thông báo job xong (`JobNotificationDelegate`);
- chạm vào Live Activity và widget (`widgetURL`).

`router.open` gán `jobsPath = [.jobID(id)]`, `selectedJobID` thành id đó, cột trái tô sáng dòng (nếu
đang hiện) và cột phải mở job.

Hai chi tiết dễ sai:

- **`.id(router.selectedJobID)` trên cột phải**: `JobDetailView` giữ ViewModel trong `@State`, mà
  `@State` chỉ nhận giá trị ban đầu MỘT lần. Chọn job khác mà View vẫn là "cùng một View" thì nó vẫn
  hiện job cũ. Đổi `.id` thì SwiftUI coi là View mới, tạo lại từ đầu, màn log của job cũ cũng đóng lại.
- **Tìm kiếm và lọc (Bài 17)**: job đang mở bị lọc khỏi danh sách thì cột phải vẫn giữ nó, chỉ là cột
  trái không còn dòng để tô sáng. Bộ nhớ offline (Bài 15) không đổi: danh sách vẫn do `JobsViewModel`
  tải và lưu như cũ, hai kiểu giao diện dùng chung một ViewModel.

## Các tab khác: giới hạn độ rộng nội dung

Form và danh sách kéo hết màn hình iPad nằm ngang (hơn 1.000 điểm) thì nhãn ở mép trái, giá trị ở mép
phải, mắt phải đảo rất xa. UIKit có "readable content guide" nhưng SwiftUI không có, nên app tự làm:

```swift
Form { ... }
    .readableContentWidth()   // DesignSystem/Components/ReadableContentWidth.swift
```

- Chỉ khi `horizontalSizeClass == .regular`: đo chiều ngang bằng `GeometryReader`, thêm lề hai bên bằng
  `contentMargins(.horizontal, lề, for: .scrollContent)` (iOS 17). Nền và thanh cuộn vẫn trải hết màn hình.
- Lề tính bằng hàm thuần `ReadableWidth.horizontalMargin(containerWidth:)`: nội dung rộng tối đa 700 điểm.
- iPhone giữ nguyên View cũ, không thêm lề hay GeometryReader nào.

Dùng ở màn Kết nối, tab Build, Máy chủ, Cài đặt. **Không** dùng ở cột chi tiết job của split view:

- Cột đó đã hẹp hơn màn hình đúng bằng cột danh sách (360 điểm khi đủ chỗ). iPad lớn nằm ngang thì nó vẫn rộng
  hơn 700 điểm, nhưng lý do dưới đây quan trọng hơn.
- Từ iOS 26, cột danh sách nổi đè lên mép trái cột chi tiết. Lề mặc định của List đã tính phần bị đè, còn lề tự đặt bằng
  `contentMargins` thì tính từ mép thật của cột, nên mép trái các thẻ bo góc nằm dưới cột danh sách.
- `contentMargins` **thay** lề mặc định chứ không cộng thêm. Vì thế khi không cần thu nội dung (cửa sổ hẹp hơn 700 điểm)
  modifier truyền `nil` (`ReadableWidth.contentMargin`), không truyền 0: lề 0 làm thẻ bo góc trải sát mép như kiểu `.grouped`.

## project.yml và Info.plist

```yaml
TARGETED_DEVICE_FAMILY: "1,2"          # 1 = iPhone, 2 = iPad (cả app và widget extension)
INFOPLIST_KEY_UISupportedInterfaceOrientations: UIInterfaceOrientationPortrait          # iPhone
INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad: UIInterfaceOrientationPortrait ... # iPad: 4 hướng
```

- Trước Bài 18 chỉ có `"1"`: trên iPad app chạy trong khung iPhone phóng to.
- Xcode ghi khoá `_iPad` thành `UISupportedInterfaceOrientations~ipad` trong Info.plist. iPad đọc khoá có
  đuôi `~ipad` thay cho khoá chung, iPhone vẫn chỉ dựng dọc.
- iPad cần đủ bốn hướng thì mới cho chia đôi màn hình (Split View, Slide Over).
- Widget extension cũng `"1,2"` để thêm được widget lên màn hình chính iPad. Live Activity thì iPad
  không có (ActivityKit chỉ chạy trên iPhone), app không cần làm gì thêm.
- Unit test `IPadInfoPlistTests` đọc Info.plist của app đã build để kiểm tra các khoá này.

## Test

| Test | Chạy ở đâu | Kiểm tra |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/SplitViewTests.swift` | Windows (`swift test`) và CI | `selectJob`, `selectedJobID`, deep link chọn đúng job, đổi máy chủ bỏ chọn, lề đọc |
| `CIAppTests/IPadInfoPlistTests.swift` | CI (macOS) | `UIDeviceFamily` = [1, 2], 4 hướng xoay trên iPad, iPhone chỉ dựng dọc |
| `JobSplitViewTests` (UI test, `CIAppUITests/SplitViewTests.swift`) | CI, máy `flows`, iPhone | Mở với `-split-view`: chạm dòng mở job, Quay lại về danh sách, deep link mở job (cả khi đang ở tab khác), link tới job không có báo lỗi, tìm kiếm |
| `IPadLayoutTests` (UI test, cùng file) | chỉ iPad Simulator; trên iPhone tự **skip** | Hai cột cạnh nhau, "Chọn một job", deep link đổi job đang xem mà danh sách vẫn còn; chụp ảnh `30-ipad-job` |

### Vì sao không vẽ ảnh iPad bằng ImageRenderer

Widget và Live Activity được vẽ thành ảnh bằng `ImageRenderer` trong unit test. Màn hình iPad thì
không được: tài liệu của `ImageRenderer` nói nó không vẽ "most types of UIKit and AppKit views",
mà `List`, `NavigationStack`, `NavigationSplitView` của SwiftUI trên iOS đều dựng bằng UIKit. Ảnh ra
chỉ có ô giữ chỗ. Ảnh iPad thật cần iPad Simulator.

### Ảnh iPad trên CI

Không thêm máy macOS riêng cho iPad: máy macOS là loại GitHub hay thiếu nhất (xem [Quy trình và CI](quy-trinh-ci.md)),
mỗi lượt CI chỉ dùng 2 máy, và thêm máy là thêm chỗ để kẹt. Thay vào đó, máy `screenshots` sau khi chụp ảnh iPhone thì bật thêm **iPad Pro 13 inch Simulator**
và chạy lại test trên đó, không build lại: bản build cho Simulator chạy được cả trên iPad vì app khai
`TARGETED_DEVICE_FAMILY: "1,2"`. Bước "Ảnh iPad" trong `.github/workflows/ci.yml`:

```bash
xcodebuild test-without-building \
  -destination "id=$UDID_CUA_IPAD" \
  -derivedDataPath DerivedData \
  -only-testing:CIAppUITests/IPadLayoutTests
```

`IPadLayoutTests` chụp `30-ipad-job.png` (iPad nằm ngang, 2752 × 2064; XCUIScreen trả pixel theo chiều dọc gốc của
iPad kèm cờ "xoay 90°" trong EXIF, nên CI xoay hẳn pixel bằng `sips` rồi bỏ cờ bằng `ci/png-bo-co-xoay.py`; chỉ xoay
mà giữ cờ thì VS Code và GitHub xoay thêm lần nữa, đúng cỡ ảnh iPad 13" mà App Store Connect yêu
cầu với app hỗ trợ iPad). Ảnh vào artifact `screenshots-screenshots` và được commit vào `docs/screenshots/` như các ảnh khác.
Máy CI không có iPad Pro Simulator thì bước này chỉ cảnh báo rồi bỏ qua.

iPad bật ngay sau loạt test iPhone trên cùng máy, nên có lượt Simulator không lên: `simctl bootstatus` chờ 3 phút rồi
dừng, và `xcodebuild` báo "Unable to find a device". Bước này vì vậy kiểm tra máy đã ở trạng thái `Booted` (đọc
`simctl list devices -j`); chưa thì tắt, `simctl erase` rồi bật lại một lần. Lần hai vẫn không lên thì bước đỏ với lỗi rõ
ràng, chứ không bỏ qua: bỏ qua thì không có ảnh iPad, và job commit ảnh (thay toàn bộ `docs/screenshots/`) sẽ xoá mất
`30-ipad-job.png`.

## Giới hạn

- iPad chỉ chạy `IPadLayoutTests` (bước "Ảnh iPad" của máy `screenshots`). Các luồng khác của split view được thử trên
  iPhone nhờ `LaunchArgument.splitView` (`testSplitViewOpensJobFromListAndDeepLink`, `testDeepLinkToMissingJobShowsErrorInSplitView`,
  `testSearchWorksInSplitView`); trên các máy iPhone `IPadLayoutTests` tự skip.
- **Trên Windows** chạy được `AppRouter` và `ReadableWidth` (`swift test`). `NavigationSplitView`, size class và
  `IPadInfoPlistTests` cần CI macOS. Xem app trên iPad thật thì cần iPad cài app ([Cài lên iPhone](cai-len-iphone.md),
  cùng cách); không cần tài khoản Apple trả phí. Thử chia đôi màn hình, Stage Manager chỉ làm được trên iPad thật
  hoặc iPad Simulator (cần Mac).

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [AppRouter.swift](../Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift): `jobsPath`, `selectedJobID` đọc từ `jobsPath`, `selectJob(id:in:)`, `open(_:)`.
2. [SplitViewTests.swift (CIKit)](../Packages/CIKit/Tests/CIFeaturesTests/SplitViewTests.swift): các tình huống chọn, bỏ chọn, chọn lại, deep link.
3. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): `usesSplitView`, `splitView` (`columnVisibility`, `preferredCompactColumn`), `.id(router.selectedJobID)` ở cột phải.
4. [ReadableWidth.swift](../Packages/CIKit/Sources/CIFeatures/Navigation/ReadableWidth.swift) rồi [ReadableContentWidth.swift](../CIApp/DesignSystem/Components/ReadableContentWidth.swift): hàm tính lề thuần, và modifier chỉ thêm lề khi `horizontalSizeClass == .regular`.
5. [project.yml](../project.yml): `TARGETED_DEVICE_FAMILY` và hai khoá `INFOPLIST_KEY_UISupportedInterfaceOrientations…`; kiểm bằng [IPadInfoPlistTests.swift](../CIAppTests/IPadInfoPlistTests.swift).
6. [SplitViewTests.swift (UI test)](../CIAppUITests/SplitViewTests.swift): `JobSplitViewTests` trên iPhone, `IPadLayoutTests` với `XCTSkipUnless`.

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `AppRouter.selectJob(id:in:)`, xoá dòng `guard id != selectedJobID else { return }`. Chạy `swift test --package-path Packages/CIKit`: `reselectingSameJobKeepsRoute` đỏ.
   Gợi ý: trên iPad, bỏ dòng này thì chạm lại dòng đang chọn sẽ làm màn chi tiết bị dựng lại từ đầu (mất vị trí cuộn, đóng màn log).
2. **Đổi độ rộng đọc.** Đổi `ReadableWidth.maxWidth` từ 700 thành 600. `centersContentOnWideScreens`, `roundsDown`, `centersContentWhenWiderThanMaxWidth`, bộ tham số 700 của `noMarginOnNarrowScreens` và của `keepsSystemMarginInNarrowColumns` đỏ; tính lại số đúng rồi sửa test.
   Gợi ý: lề = (độ rộng màn hình − 600) / 2, làm tròn xuống. Ảnh iPhone trên CI không đổi, vì sao?
3. **Mở rộng.** Thêm `public func selectNextJob(in jobs: [Job])` vào `AppRouter`: chọn job ngay sau job đang chọn (chưa chọn thì chọn job đầu, đang ở cuối thì giữ nguyên). Viết 2–3 test trong `JobSelectionTests`.
   Gợi ý: tìm vị trí bằng `jobs.firstIndex(where:)` rồi gọi lại `selectJob(id:in:)`, đừng gán `jobsPath` trực tiếp.
4. **Xem CI bắt lỗi.** Trong `project.yml`, đổi `TARGETED_DEVICE_FAMILY` của target CIApp từ `"1,2"` thành `"1"`, mở Pull Request (CI tự sinh lại project trước khi build). Trên máy `flows`, `IPadInfoPlistTests.supportsIPhoneAndIPad` đỏ.
   Gợi ý: Windows không bắt được lỗi này vì `swift test` không build app; trả lại `"1,2"` sau khi xem.

**Tự kiểm tra:**

1. Vì sao dùng `horizontalSizeClass` thay cho "máy này có phải iPad không"?
2. Vì sao job đang chọn đọc từ `jobsPath` thay vì giữ một biến `selectedJobID` riêng?
3. Bỏ `.id(router.selectedJobID)` ở cột phải thì chuyện gì xảy ra, và vì sao (gợi ý: `@State`)?
4. `preferredCompactColumn` dùng khi nào?
5. Vì sao không vẽ ảnh iPad bằng `ImageRenderer` trong unit test?

<details>
<summary>Gợi ý trả lời</summary>

1. Cùng một iPad có lúc rộng lúc hẹp (chia đôi màn hình, Stage Manager); size class đổi thì SwiftUI vẽ lại đúng kiểu giao diện.
2. Một nguồn sự thật: đổi giữa split view và NavigationStack (đổi cỡ cửa sổ) vẫn mở đúng job, và mọi đường mở job (`router.open`) chạy y như trên iPhone.
3. `JobDetailView` giữ ViewModel trong `@State`, mà `@State` chỉ nhận giá trị ban đầu một lần: chọn job khác vẫn hiện job cũ. Đổi `.id` thì SwiftUI tạo View mới.
4. Khi split view thu lại thành một ngăn xếp (màn hình hẹp): nó chọn cột nằm trên cùng.
5. `ImageRenderer` không vẽ phần lớn view UIKit, mà `List`, `NavigationStack`, `NavigationSplitView` trên iOS dựng bằng UIKit: ảnh chỉ có ô giữ chỗ.

</details>
