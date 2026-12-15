# Bài 19: Animation và haptics

[← Bài 18](bai-18-ipad.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 20 →](bai-20-firebase.md)

App có thêm hiệu ứng chuyển động và rung, nhưng **chỉ ở chỗ có ý nghĩa**: mỗi hiệu ứng báo cho người dùng biết có gì vừa đổi, không có hiệu ứng chỉ để trang trí.

Trước bài này mọi thay đổi xảy ra "cái rụp": icon trạng thái đổi ngay, job mới chen vào đầu danh sách, nên người dùng dễ bỏ lỡ việc build vừa xong. Chuyển động nhỏ giúp mắt thấy *cái gì* vừa đổi; rung báo kết quả build khi người dùng không nhìn màn hình. Bài này cũng cho thấy cách làm cho đúng với người bật **Giảm chuyển động**, và cách giữ UI test ổn định khi app có animation.

| Chỗ | Hiệu ứng | Rung (iPhone thật) |
| --- | --- | --- |
| Huy hiệu trạng thái job (danh sách, chi tiết) | Đang chờ → đang chạy → xong: icon mới thay icon cũ, màu chuyển dần | Build **mình vừa bắt đầu** xong: thành công (`.success`) hoặc lỗi (`.error`) |
| Danh sách job | Job mới (vừa build) chèn vào đầu danh sách, đổi bộ lọc: các dòng trượt mượt | Đổi bộ lọc: `.selection`. Kéo làm mới xong: chạm nhẹ, không tải được thì `.error` |
| Nút **Build** | Đang gửi yêu cầu: icon máy bay giấy nhấp nháy thay cho vòng xoay | |
| Tab **Máy chủ** | Số job trong "Đang chạy (2)", "Hàng đợi (1)": chữ số cuộn lên/xuống | |

<img src="screenshots/31-hieu-ung.png" width="240">

*Ảnh `31-hieu-ung`: build vừa xong trong UI test có bật hiệu ứng. Ảnh tĩnh không cho thấy chuyển động: xem video `ui-flow-video-flows` trong artifact của CI.*

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Quy tắc (thuần) | `Packages/CIKit/Sources/CIFeatures/Feedback/FeedbackRules.swift` | `HapticRules`: khi nào rung, rung kiểu gì. `MotionLevel`: hiệu ứng đầy đủ, chỉ mờ (Giảm chuyển động) hay tắt (UI test). Không import SwiftUI, test được trên Windows |
| Đổi sang SwiftUI | `CIApp/Feedback/Feedback+SwiftUI.swift` | `Haptic` → `SensoryFeedback`; `MotionLevel` → `Animation`, `ContentTransition` |
| Huy hiệu trong danh sách | `CIApp/Features/Jobs/JobComponents.swift` (`JobStateIcon`) | `.contentTransition(.symbolEffect(.replace))` + `.animation(_:value:)` |
| Danh sách | `CIApp/Features/Jobs/JobsView.swift`, `Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift` | Animation khi thêm/bớt dòng; rung khi đổi bộ lọc; `refresh()` tạo sự kiện rung khi kéo làm mới xong |
| Chi tiết job | `CIApp/Features/JobDetail/JobDetailView.swift` | Đầu trang đổi trạng thái mượt; rung khi job `startedHere` kết thúc |
| Nút Build | `CIApp/Features/Build/BuildView.swift` | Icon `.symbolEffect(.pulse, options: .repeating)` thay vòng xoay khi đang gửi; mở chi tiết job với `startedHere: true` |
| Số liệu | `CIApp/Features/Status/StatusView.swift` | `.contentTransition(.numericText(value:))` trên tiêu đề mục |

## Huy hiệu trạng thái: `contentTransition` và `symbolEffect`

```swift
Image(systemName: state.systemImage)          // "clock.fill" → "arrow.triangle.2.circlepath.circle.fill" → "checkmark.circle.fill"
    .foregroundStyle(state.color)
    .contentTransition(.symbolEffect(.replace))  // icon cũ thu nhỏ, icon mới phóng to
    .animation(.smooth, value: state)            // có animation thì content transition mới chạy
```

- **`contentTransition(_:)`** (iOS 16) chọn cách *nội dung* của một view đổi: chữ, chữ số, icon. Nó **chỉ chạy khi thay đổi nằm trong một animation**. Thiếu `.animation(_:value:)` (hoặc `withAnimation`) thì icon vẫn nhảy thẳng sang icon mới.
- **`.symbolEffect(.replace)`** (`ReplaceSymbolEffect`, iOS 17) là hiệu ứng thay icon SF Symbols: mặc định icon cũ thu nhỏ, icon mới phóng to (`downUp`).
- **`.animation(_:value:)`** gắn animation cho mọi thay đổi bên trong view **khi `value` đổi**. Ở đây `value` là trạng thái job: ViewModel đổi `job` lúc tải lại, không cần `withAnimation` trong ViewModel (ViewModel không import SwiftUI).
- Màu (`foregroundStyle`) đổi trong cùng animation nên chuyển dần từ xám sang xanh.
- Hiệu ứng nhấp nháy của icon "đang chạy" (`.symbolEffect(.pulse, options: .repeating, isActive:)`) có từ trước, giữ nguyên.

Màn chi tiết làm tương tự cho icon lớn và dòng chữ trạng thái ("Đang chạy" → "Thành công"); chữ đổi bằng `.contentTransition(.opacity)` (mờ chéo).

## Job mới trong danh sách

```swift
List { ForEach(model.visibleJobs) { ... } }
    .animation(.smooth, value: model.visibleJobs.map(\.id))
```

Khi danh sách mã job đổi (tự làm mới thấy job mới, đổi bộ lọc, gõ tìm kiếm), `List` chèn và xoá dòng có animation: dòng mới trượt vào, các dòng dưới dịch xuống. Chỉ theo dõi **mã** job: job đổi trạng thái (cùng mã) thì danh sách không chạy animation, chỉ huy hiệu của dòng đó đổi.

Không dùng `.transition(...)` trên từng dòng: `List` tự quyết định cách chèn/xoá dòng, transition tự đặt trên dòng của `List` không chạy ổn định. Cần hiệu ứng riêng cho từng dòng thì dùng `ScrollView` + `LazyVStack`, nhưng sẽ mất kéo làm mới, vuốt dòng và giao diện chuẩn của `List`.

## Nút Build đang gửi: `symbolEffect(.pulse)`

```swift
ToolbarItem(placement: .confirmationAction) {
    if model.isSubmitting {
        Image(systemName: "paperplane.fill")
            .foregroundStyle(.tint)
            .symbolEffect(.pulse, options: .repeating, isActive: motion != .off)
            .accessibilityLabel(Text("Đang gửi"))
    } else {
        Button("Build") { Task { await model.submit() } }
    }
}
```

Trước đây trong lúc gửi, nút Build được thay bằng vòng xoay `ProgressView`. Bây giờ là icon máy bay giấy nhấp nháy, VoiceOver đọc "Đang gửi". `.pulse` (`PulseSymbolEffect`, iOS 17) làm icon mờ đi rồi rõ lại, lặp lại tới khi view biến mất.

`if` nằm **ngoài** nút như trước, còn nút vẫn là `Button("Build")` chữ đơn giản. Không đặt `if` bên trong nhãn của Button: nhãn không còn là chữ đơn giản thì SwiftUI phải nhúng view tuỳ biến vào thanh điều hướng, và audit dễ báo "Text clipped" (chuyện đã gặp với nút **Thao tác** ở màn chi tiết job).

Đã cân nhắc mà không dùng:

- **`phaseAnimator`** (iOS 17): đi lần lượt qua các "pha". Không có `trigger` thì lặp **mãi mãi**, kể cả khi không gửi gì: tốn pin, và XCUITest chờ app "đứng yên" trước mỗi thao tác nên UI test chậm hẳn. Có `trigger` thì mỗi lần trigger đổi chỉ chạy một vòng, không hợp với trạng thái "đang gửi" kéo dài không biết bao lâu. `phaseAnimator` hợp với hiệu ứng nhiều bước chạy một lần, ví dụ nút nảy lên rồi về chỗ cũ khi bấm.
- **`keyframeAnimator`** (iOS 17): điều khiển nhiều giá trị (vị trí, góc, tỉ lệ) theo mốc thời gian, ví dụ icon rung lắc khi lỗi. Mạnh nhưng nhiều code; ở đây hiệu ứng có sẵn của SF Symbols đã đủ.

## Số liệu: `numericText`

```swift
SectionHeader("Đang chạy (\(jobs.count))")
    .contentTransition(.numericText(value: Double(jobs.count)))
    .animation(.smooth, value: jobs.count)
```

`.numericText(value:)` (iOS 17) cho chữ số **cuộn**: số tăng thì cuộn lên, giảm thì cuộn xuống (truyền `value` để SwiftUI biết chiều). Chữ không phải số trong câu giữ nguyên.

## `matchedGeometryEffect`: chưa dùng

`matchedGeometryEffect` cho một view "bay" từ chỗ này sang chỗ khác, ví dụ vạch chọn trượt giữa các nút lọc tự vẽ. Bộ lọc của app là `Menu` + `Picker` **của hệ thống** (iOS tự vẽ, tự đóng menu sau khi chọn), không có hai view của app để ghép với nhau. Đổi sang nút lọc tự vẽ chỉ để có hiệu ứng thì mất giao diện chuẩn, nên chưa làm.

## Haptics: `.sensoryFeedback`

```swift
// Chi tiết job: trigger là trạng thái job, closure nhận giá trị cũ và mới
.sensoryFeedback(trigger: job.state) { old, new in
    HapticRules.jobStateChanged(from: old, to: new, isOwnJob: startedHere)?.sensoryFeedback
}

// Danh sách: rung khi bộ lọc đổi, và sau mỗi lần kéo làm mới
.sensoryFeedback(trigger: model.filter) { old, new in
    HapticRules.filterChanged(from: old, to: new)?.sensoryFeedback
}
.sensoryFeedback(trigger: model.refreshHaptic) { _, event in event?.haptic?.sensoryFeedback }
```

- **`sensoryFeedback(_:trigger:)`** (iOS 17) rung một kiểu cố định mỗi khi `trigger` đổi. Bản **`sensoryFeedback(trigger:_:)`** nhận closure `(cũ, mới) -> SensoryFeedback?`: trả `nil` là không rung. App dùng bản closure để quyết định theo giá trị cũ và mới.
- **Logic "khi nào rung" nằm ở `HapticRules`** (Foundation thuần), trả về `Haptic` của app; `Feedback+SwiftUI.swift` đổi nó sang `SensoryFeedback`. Nhờ vậy quy tắc có unit test chạy trên Windows.
- **Kéo làm mới:** `trigger` phải *đổi* thì mới rung, mà hai lần làm mới liên tiếp có thể cùng kết quả. `JobsViewModel.refresh()` tạo `HapticEvent(number:haptic:)` với `number` tăng mỗi lần. Tự làm mới mỗi 5 giây gọi `refreshHead()`, không tạo sự kiện nên không rung.

| Khi nào | Rung | Vì sao |
| --- | --- | --- |
| Job **mình vừa tạo** (nút Build, "Chạy lại") chuyển từ chưa xong sang thành công | `.success` | Người dùng đang chờ kết quả này |
| … sang lỗi | `.error` | |
| … bị huỷ | không | Chính người dùng bấm huỷ (đã có hộp thoại xác nhận) |
| Job mở từ danh sách hay tab Máy chủ đổi trạng thái | không | Job của người khác: rung liên tục sẽ phiền |
| Mở một job đã xong từ trước | không | Không có thay đổi nào vừa xảy ra |
| Đổi bộ lọc trạng thái | `.selection` | Xác nhận đã chọn |
| Kéo làm mới xong | chạm nhẹ (`.impact(weight: .light)`); không tải được: `.error` | Biết đã làm mới xong mà không cần nhìn |

"Job mình vừa tạo" là `JobDetailView(api:job:startedHere: true)`: BuildView và nút "Chạy lại" truyền `true`, các chỗ khác dùng mặc định `false`.

## Trợ năng: Giảm chuyển động (Reduce Motion)

Người dùng bật **Cài đặt › Trợ năng › Chuyển động › Giảm chuyển động** thường vì chuyển động trên màn hình làm họ chóng mặt. Apple ghi trong tài liệu của `accessibilityReduceMotion`: khi bật, giao diện nên tránh animation lớn, nhất là animation giả không gian ba chiều. App đọc giá trị này bằng `@Environment(\.accessibilityReduceMotion)` và chọn `MotionLevel`:

| | Bình thường (`.full`) | Giảm chuyển động (`.fadeOnly`) |
| --- | --- | --- |
| Đổi icon trạng thái | `.symbolEffect(.replace)` (phóng to/thu nhỏ) | `.opacity` (mờ chéo) |
| Đổi màu, chữ trạng thái | `.smooth` | `.easeInOut(duration: 0.2)`, chỉ mờ/đổi màu |
| Dòng job mới, đổi bộ lọc | Dòng trượt vào, các dòng khác dịch xuống | Không animation: dòng hiện ra ngay |
| Chữ số | `.numericText` (cuộn) | `.opacity` |
| Nút Build đang gửi | `.pulse` | `.pulse` (chỉ đổi độ mờ, không di chuyển) |
| Icon "đang chạy" nhấp nháy | Có | Không (như trước Bài 19) |

Rung không bị ảnh hưởng bởi Giảm chuyển động: rung không phải chuyển động trên màn hình. Người dùng tắt rung trong phần cài đặt Âm thanh & Cảm ứng của iOS.

## UI test: tắt hiệu ứng mới, trừ một test

Ảnh chụp màn hình và kiểm tra trợ năng (audit) rất nhạy với animation: chụp đúng lúc icon đang phóng to hay dòng đang trượt thì ảnh lệch, audit báo lỗi lúc có lúc không. Có ba cách tắt:

| Cách | Tắt gì | Chọn? |
| --- | --- | --- |
| `UIView.setAnimationsEnabled(false)` lúc app khởi động | **Mọi** animation của UIKit: chuyển màn hình, menu, bảng chia sẻ, thanh tìm kiếm… | Không: đổi hành vi của mọi UI test cũ cùng lúc, và không chắc tắt hết animation của SwiftUI |
| `.transaction { $0.animation = nil }` ở gốc app | Mọi animation SwiftUI của app, kể cả animation có sẵn của hệ thống | Không: cũng đổi hành vi test cũ |
| **`MotionLevel.off`: chỉ tắt các hiệu ứng mới của Bài 19** | Chỉ những gì bài này thêm | **Có** |

`MotionLevel.resolve(reduceMotion:isUITesting:animationsInUITest:)` trả `.off` khi app chạy trong UI test (`-ui-testing`), **trừ khi** test truyền thêm `LaunchArgument.animations` (`-ui-test-animations`). Nhờ vậy:

- Các UI test cũ (ảnh 01–30, audit, luồng chính, offline, tìm kiếm…) chạy y như trước Bài 19.
- **`AnimationTests`** (máy `flows`) bật hiệu ứng: bắt đầu build với `-fast-demo-jobs`, chờ job #111 thành "Thành công", chụp ảnh `31-hieu-ung`, sang tab Job chờ #111 hiện ra, đổi bộ lọc sang "Thành công". Video `ui-flow-video-flows` của CI cho thấy các hiệu ứng.

`AnimationTests` chờ dòng bị lọc **biến mất hẳn** (`exists == false`, tối đa 5 giây) thay vì kiểm tra ngay, vì dòng đang trượt ra vẫn còn trong cây trợ năng một lúc.

### Haptics không kiểm tra được bằng UI test

Simulator không có Taptic Engine, và XCUITest không có API nào đọc được máy vừa rung. Vì vậy:

- **Quy tắc** chọn kiểu rung được unit test (`Packages/CIKit/Tests/CIFeaturesTests/FeedbackRulesTests.swift`, chạy cả trên Windows).
- **UI test** chỉ đi qua các chỗ gọi `.sensoryFeedback` (job xong, đổi bộ lọc) để chắc app không lỗi.
- Cảm giác rung thật chỉ kiểm được trên iPhone thật ([Cài lên iPhone](cai-len-iphone.md)).

## Test

| Test | Chạy ở đâu | Kiểm tra |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/FeedbackRulesTests.swift` | Windows (`swift test`) và CI | Job của mình xong → `.success`/`.error`; huỷ, job người khác, job đã xong từ trước → không rung; bộ lọc → `.selection`; kéo làm mới → chạm nhẹ / `.error`, mỗi lần một sự kiện mới, tự làm mới không rung; `MotionLevel` theo Giảm chuyển động và UI test |
| `CIAppUITests/AnimationTests.swift` | CI macOS (máy `flows`) | Build với hiệu ứng bật tới khi xong, job mới hiện trong danh sách, đổi bộ lọc; ảnh `31-hieu-ung` |

**CI kiểm tra bài này thế nào:** máy `flows` chạy `AnimationTests.testBuildFinishesWithAnimations` (chụp `docs/screenshots/31-hieu-ung.png`, đăng vào comment PR) và quay video toàn bộ UI test của máy đó: tải artifact `ui-flow-video-flows` ở cuối trang run để xem chuyển động. Các UI test khác (ảnh 01–30, audit) chạy với `MotionLevel.off` nên ảnh của chúng không đổi vì bài này.

## Thử trên iPhone

1. Mở **Build**, bấm **Build** (dùng dữ liệu mẫu cũng được): nút nhấp nháy một chút, mở chi tiết job.
2. Chờ: huy hiệu đổi từ đồng hồ sang vòng xoay rồi dấu tích, máy rung kiểu "thành công" khi xong.
3. Bật **Giảm chuyển động** rồi làm lại: icon chỉ mờ chéo, danh sách không trượt.

## Giới hạn

- **Rung chỉ cảm được trên iPhone thật** (Simulator và iPad không có Taptic Engine). Cài bản `.ipa` của CI bằng Sideloadly ([Cài lên iPhone](cai-len-iphone.md)) là đủ, không cần tài khoản Apple trả phí.
- **Trên Windows** chạy được `HapticRules`, `MotionLevel` và sự kiện rung của `JobsViewModel` (`swift test`). `Feedback+SwiftUI.swift` và mọi View dùng `symbolEffect`, `contentTransition`, `sensoryFeedback` chỉ biên dịch được trên CI macOS. Muốn xem chuyển động mà không có máy Apple thì xem video `ui-flow-video-flows`.
- Ảnh chụp tĩnh (ảnh 31) không cho thấy hiệu ứng: `snapshot` chờ animation chạy xong mới chụp.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [FeedbackRules.swift](../Packages/CIKit/Sources/CIFeatures/Feedback/FeedbackRules.swift): `Haptic`, `HapticEvent` (vì sao có `number`), `HapticRules.jobStateChanged`, `MotionLevel.resolve`.
2. [FeedbackRulesTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeedbackRulesTests.swift): bảng "khi nào rung" viết thành test, kể cả các trường hợp **không** rung.
3. [Feedback+SwiftUI.swift](../CIApp/Feedback/Feedback+SwiftUI.swift): `Haptic` → `SensoryFeedback`; `MotionLevel` → `change`, `listChange`, `symbolTransition`.
4. [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift): `JobStateIcon` với `.contentTransition` + `.animation(_:value:)`.
5. [JobDetailView.swift](../CIApp/Features/JobDetail/JobDetailView.swift): `.sensoryFeedback(trigger: job.state)` và `startedHere`.
6. [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift): `refresh()` tạo `HapticEvent`, `refreshHead()` thì không.
7. [AnimationTests.swift](../CIAppUITests/AnimationTests.swift): UI test duy nhất bật hiệu ứng (`LaunchArgument.animations`).

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `HapticRules.jobStateChanged`, đổi `case .failed: .error` thành `case .failed, .cancelled: .error` (và bỏ `.cancelled` ở dòng dưới). Chạy `swift test --package-path Packages/CIKit`: `cancelledJobDoesNotVibrate` đỏ.
   Gợi ý: đọc lại bảng "Khi nào / Rung / Vì sao" ở trên: vì sao huỷ không rung?
2. **Trigger không đổi thì không rung.** Trong `JobsViewModel.refresh()`, thay `(refreshHaptic?.number ?? 0) + 1` bằng `1`. `eachRefreshMakesNewEvent` đỏ.
   Gợi ý: `.sensoryFeedback` chỉ rung khi giá trị `trigger` **khác** lần trước; hai lần làm mới cùng kết quả thì sự kiện giống hệt nhau.
3. **Mở rộng.** Cho job của mình bị huỷ rung nhẹ kiểu cảnh báo: thêm `case warning` vào `Haptic`, trả `.warning` trong `jobStateChanged` khi `new == .cancelled`, sửa test `cancelledJobDoesNotVibrate` cho khớp. `swift test` xanh, nhưng đẩy lên CI thì **build đỏ**.
   Gợi ý: `switch` trong `Feedback+SwiftUI.swift` phải đủ mọi case; Windows không biên dịch file này. Thêm `case .warning: .warning` (`SensoryFeedback.warning`, iOS 17).
4. **Xem chuyển động trên CI.** Trong `Feedback+SwiftUI.swift`, đổi `case .full: .smooth` của `change` thành `.bouncy`, đẩy nhánh lên, tải `ui-flow-video-flows` và xem đoạn `testBuildFinishesWithAnimations`. Ảnh `31-hieu-ung` gần như không đổi.
   Gợi ý: so với video của lần chạy trước; nhớ rằng người bật Giảm chuyển động vẫn chỉ thấy `.easeInOut(duration: 0.2)`.

**Tự kiểm tra:**

1. Vì sao `.contentTransition(...)` không có tác dụng nếu thiếu `.animation(_:value:)` hay `withAnimation`?
2. `.animation(.smooth, value: model.visibleJobs.map(\.id))` theo dõi mã job chứ không theo dõi cả job: khác nhau ở đâu?
3. Bật Giảm chuyển động thì cái gì vẫn còn, cái gì tắt? Rung có bị tắt không?
4. Vì sao không tắt animation trong UI test bằng `UIView.setAnimationsEnabled(false)`?
5. Vì sao `phaseAnimator` không hợp với nút Build đang gửi?

<details>
<summary>Gợi ý trả lời</summary>

1. Content transition chỉ chạy khi thay đổi nằm trong một animation; thiếu animation thì nội dung nhảy thẳng sang giá trị mới.
2. Danh sách chỉ chạy animation khi có dòng thêm/bớt hay đổi thứ tự; job đổi trạng thái (cùng mã) thì chỉ huy hiệu của dòng đó đổi.
3. Còn: mờ dần, đổi màu, `.pulse` của nút Build. Tắt: phóng to/thu nhỏ icon, dòng trượt, chữ số cuộn, icon "đang chạy" nhấp nháy. Rung không bị tắt (tắt trong cài đặt Âm thanh & Cảm ứng).
4. Nó tắt mọi animation UIKit (chuyển màn hình, menu, bảng chia sẻ…), đổi hành vi của mọi UI test cũ; `MotionLevel.off` chỉ tắt hiệu ứng của bài này.
5. Không có `trigger` thì lặp mãi (tốn pin, XCUITest chờ app đứng yên nên chậm); có `trigger` thì chỉ chạy một vòng, không hợp với trạng thái "đang gửi" kéo dài.

</details>
