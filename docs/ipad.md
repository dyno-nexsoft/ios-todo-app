# Giao diện iPad với NavigationSplitView (Bài 18)

[← README](../README.md)

Từ Bài 18 app chạy cả trên iPad. Tab **Job** trên màn hình rộng chia hai cột: danh sách job bên trái,
chi tiết job bên phải. Trên iPhone mọi thứ giữ nguyên như trước.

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
- **`preferredCompactColumn`** (iOS 17) chọn cột nằm trên cùng khi split view **thu lại** thành một
  ngăn xếp (màn hình hẹp). Bấm "Quay lại" thì SwiftUI ghi `.sidebar` vào binding này.
- **Chưa chọn job**: cột phải hiện `ContentUnavailableView` "Chọn một job".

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

Dùng ở màn Kết nối, tab Build, Máy chủ, Cài đặt và cột chi tiết job.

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
| `JobSplitViewTests` (UI test) | CI, máy `flows`, iPhone | Mở với `-split-view`: chạm dòng mở job, Quay lại về danh sách, deep link mở job (cả khi đang ở tab khác), link tới job không có báo lỗi, tìm kiếm |
| `IPadLayoutTests` (UI test) | chỉ iPad Simulator; trên iPhone tự **skip** | Hai cột cạnh nhau, "Chọn một job", deep link đổi job đang xem mà danh sách vẫn còn; chụp ảnh `30-ipad-job` |

### Vì sao không vẽ ảnh iPad bằng ImageRenderer

Widget và Live Activity được vẽ thành ảnh bằng `ImageRenderer` trong unit test. Màn hình iPad thì
không được: tài liệu của `ImageRenderer` nói nó không vẽ "most types of UIKit and AppKit views",
mà `List`, `NavigationStack`, `NavigationSplitView` của SwiftUI trên iOS đều dựng bằng UIKit. Ảnh ra
chỉ có ô giữ chỗ. Ảnh iPad thật cần iPad Simulator.

### Đề xuất: thêm máy iPad vào CI

Thêm một dòng vào ma trận của job `test` trong `.github/workflows/ci.yml` và cho bước bật Simulator chọn
máy theo dòng đó (GitHub cho tối đa 5 máy macOS cùng lúc: 4 máy test + 1 máy build-ipa là vừa đủ):

```yaml
      matrix:
        include:
          # ... audit, screenshots, flows như cũ ...
          - key: ipad
            name: giao diện iPad
            device: iPad
            tests: "-only-testing:CIAppUITests/IPadLayoutTests"

    steps:
      - name: Bật Simulator
        id: sim
        env:
          # Dòng nào không ghi `device` thì dùng iPhone như cũ
          DEVICE_PREFIX: ${{ matrix.device || 'iPhone' }}
        run: |
          DEVICE=$(xcrun simctl list devices available -j \
            | jq -c --arg prefix "$DEVICE_PREFIX" \
              '[.devices | to_entries[] | select(.key | test("iOS")) | .value[] | select(.name | startswith($prefix))] | last')
          # ... phần còn lại giữ nguyên ...
```

Máy `flows` không cần sửa: `IPadLayoutTests` tự skip trên iPhone. Ảnh `30-ipad-job.png` (iPad nằm
ngang) sẽ nằm trong artifact `screenshots-ipad` và được commit vào `docs/screenshots/` như các ảnh khác.
