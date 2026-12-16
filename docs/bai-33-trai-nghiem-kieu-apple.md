# Bài 33: Trải nghiệm kiểu app Apple: nhập liệu, thao tác nhanh, phản hồi

[← Bài 32](bai-32-server-sent-events.md) · [Lộ trình](lo-trinh-bai-hoc.md)

Bài 6 làm app *trông* giống app của Apple (màu, icon, kiểu danh sách). Bài này làm app *dùng* giống app của
Apple. Một agent đóng vai người dùng đã thử app trên iPhone, iPad và iPhone Duo, rồi ghi lại những chỗ khựng tay.
Mỗi mục dưới đây là một chỗ như vậy, kèm quy tắc trong Human Interface Guidelines (HIG) và cách sửa.

| Chỗ khựng tay | Quy tắc (HIG) | Sửa thế nào | Ở đâu trong code |
| --- | --- | --- | --- |
| Ô `build_number` mở bàn phím số rồi không đóng được | Bàn phím luôn phải có đường thoát | Nút "Xong" phía trên bàn phím, Return chuyển sang ô kế tiếp, cuộn thì bàn phím trượt xuống | `BuildView` (`@FocusState`, `ToolbarItemGroup(placement: .keyboard)`) |
| Ô API key: Return chỉ cất bàn phím; nút "Lưu" mờ trông như chữ gợi ý | Phím Return làm việc chính của ô | Return là lưu; nút chỉ hiện khi đã gõ | `APIKeySection` (SettingsSections.swift) |
| Muốn chạy lại job lỗi phải mở chi tiết, rồi mở menu "…" | Thao tác hay dùng nên có lối tắt | Vuốt dòng: "Chạy lại" hoặc "Huỷ" | `JobSwipeActions` (JobComponents.swift), `JobsViewModel.perform(_:on:)` |
| "Huỷ job" nằm đầu menu "…" | Thao tác phá huỷ đặt cuối, tách nhóm | Đưa xuống cuối, trong `Section` riêng | `JobDetailView.actionsMenu` |
| "Đặt lại" xoá cả form không hỏi | Hỏi lại trước khi làm mất dữ liệu | Nút mờ khi chưa sửa gì; có sửa thì hỏi lại | `BuildViewModel.hasChanges`, `BuildView` |
| Đang lọc mà không nhận ra, tưởng mất job | Cho người dùng biết họ đang ở đâu | Dòng "Đang lọc: Lỗi · Bỏ lọc" đầu danh sách | `ActiveFilterRow` trong `JobComponents.swift` |
| Màn Log của job đang chờ vừa có vòng xoay vừa ghi "Log trống" | Trạng thái phải nhất quán | Tách "Đang chờ log" và "Log trống" | `LogView` (`overlay`) |
| "3 phút trước" đứng yên | Thông tin trên màn hình phải đúng lúc đang nhìn | `TimelineView` vẽ lại mỗi phút | `JobRow` |
| Icon chia sẻ khác nhau giữa hai menu | Một việc, một chữ, một icon | Cùng `square.and.arrow.up` | `JobContextMenu`, `JobDetailView` |

## 1. Ô nhập và bàn phím

### Bàn phím phải có đường thoát

Bàn phím chữ có phím Return. Bàn phím số (`.numberPad`) thì **không**, nên nếu không làm gì thêm, người dùng mở
nó ra rồi không có cách nào đóng lại. Apple xử lý bằng một thanh phía trên bàn phím có nút "Xong":

```swift
@FocusState private var focusedField: String?   // ô đang có bàn phím; nil = bàn phím đóng

.toolbar {
    ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button("Xong") { focusedField = nil }
    }
}
```

`@FocusState` là "ô nào đang được gõ". Gán `nil` thì không ô nào được gõ, và bàn phím đóng. Mỗi ô gắn vào nó bằng
`.focused($focusedField, equals: field.id)`. Ô nằm trong một View con (`FormFieldRow`), nên View con nhận
`FocusState<String?>.Binding`, tương tự cách `@Binding` truyền một `@State` xuống.

Trên iPhone, nút "Xong" nằm trên thanh ngay trên bàn phím. Trên iPad và iPhone Duo mở ra, iOS 26 trở lên vẽ nó
thành một viên thuốc kính nổi cạnh ô đang gõ. Code giống nhau, chỉ có cách vẽ khác.

### Return chuyển sang ô kế tiếp

Trong form Danh bạ, Return ở ô "Tên" chuyển sang ô "Họ". Phím hiện mũi tên "›" (`.next`). Ở ô cuối, phím thành
"Xong" (`.done`) và đóng bàn phím:

```swift
TextField(...)
    .focused(focus, equals: field.id)
    .submitLabel(nextField == nil ? .done : .next)
    .onSubmit { focus.wrappedValue = nextField }   // nil ở ô cuối: đóng bàn phím
```

`nextTypedField(after:)` tìm ô kế tiếp. Nó chỉ tính các ô gõ phím (`FormField.usesKeyboard`). Công tắc và
menu chọn không nhận bàn phím, nên bỏ qua.

### Cuộn thì bàn phím trượt xuống

`.scrollDismissesKeyboard(.interactively)`: kéo form xuống thì bàn phím đi theo ngón tay, như trong Tin nhắn.

### Có nên đóng bàn phím khi chạm ra ngoài?

App của Apple **không** làm vậy. Cài đặt, Danh bạ, Ghi chú đều không đóng bàn phím khi chạm vào chỗ trống. Chạm
ra ngoài thường trúng một dòng khác, một công tắc hay một nút. Nếu gắn `onTapGesture` để đóng bàn phím, cú chạm
đó vừa đóng bàn phím vừa có thể bật nhầm công tắc. Muốn đóng bàn phím thì dùng ba cách trên: Return, "Xong",
hoặc cuộn.

### Ô bí mật và `textContentType`

`SecureField` đã ẩn ký tự và tắt gợi ý chữ. Trước đây ô API key có thêm `.textContentType(.password)`. Kiểu này
báo cho iOS rằng đây là mật khẩu đăng nhập, nên iOS mời tự điền và đề xuất lưu mật khẩu, mà API key thì không
phải mật khẩu đăng nhập. Bỏ dòng đó đi. Thanh "Passwords" vẫn còn, vì iOS gắn nó vào mọi ô ẩn ký tự, nhưng iOS
không còn coi ô này là ô đăng nhập nữa.

### Đừng để nút bị mờ trông như chữ gợi ý

Trong `Form`, nút bị `.disabled` có màu xám, giống hệt chữ gợi ý "Dán API key" của ô ngay trên. Kết quả là hai
dòng xám chồng nhau, không dòng nào trông như nút. Cách của app: nút "Lưu vào Keychain" **chỉ hiện khi ô đã có
chữ**, và Return cũng lưu luôn (`.submitLabel(.done)` + `.onSubmit`).

## 2. Thao tác nhanh: vuốt dòng

Mail cho vuốt một thư để lưu trữ hay đánh dấu. App làm tương tự: vuốt một dòng job sang trái.

```swift
// JobsView: gắn vào mỗi dòng
.swipeActions(edge: .trailing) {
    JobSwipeActions(job: job, cancel: { jobToCancel = job }) {   // "Huỷ" thì hỏi lại trước
        Task { await model.perform(.retry, on: job) }
    }
}

// JobComponents.swift: nút nào hiện tuỳ trạng thái job
struct JobSwipeActions: View {
    let job: Job
    let cancel: () -> Void
    let retry: () -> Void

    var body: some View {
        if JobDetailViewModel.canCancel(job) {
            Button("Huỷ", systemImage: "stop.circle", action: cancel)
                .tint(.red)
        }
        if JobDetailViewModel.canRetry(job) {
            Button("Chạy lại", systemImage: "arrow.clockwise", action: retry)
                .tint(.blue)
        }
    }
}
```

Ba điểm cần chú ý:

1. **Dùng chung một quy tắc.** Thao tác nào hợp lệ thì vuốt và menu "…" phải trả lời giống nhau. Quy tắc nằm
   ở một chỗ, `JobDetailViewModel.canCancel(_:)`/`canRetry(_:)`, và cả hai nơi đều gọi nó.
2. **Không dùng `role: .destructive` cho "Huỷ".** Trong `List`, vai trò này làm SwiftUI trượt dòng ra khỏi danh
   sách như khi xoá thư. Job huỷ xong vẫn còn trong danh sách (trạng thái "Đã huỷ"), nên ở đây chỉ tô đỏ bằng
   `.tint(.red)`.
3. **Lỗi thao tác khác lỗi tải.** `errorMessage` của danh sách là lỗi *tải* ("Không tải được", có nút thử lại). Vuốt
   "Huỷ" bị máy chủ từ chối là lỗi *thao tác*, nên có biến riêng `actionError`, hiện thành alert. Test
   `swipeActionErrorDoesNotLookLikeLoadError` giữ cho hai loại lỗi không lẫn vào nhau.

Xong một thao tác thì `perform(_:on:)` tải lại trang đầu. Job mới của "Chạy lại" hiện lên đầu danh sách, theo
animation chèn dòng đã có từ Bài 19.

## 3. Thao tác phá huỷ: cuối menu, và hỏi lại

### Thứ tự trong menu

Trong menu của Tệp hay Ảnh, "Xoá" luôn nằm **cuối**, màu đỏ, tách khỏi các mục khác bằng một đường kẻ. Ngón tay mở
menu ra không chạm trúng nó đầu tiên. Trong SwiftUI, đặt mục đó vào một `Section` riêng ở cuối `Menu`:

```swift
Menu {
    Button("Chạy lại", ...)
    ShareLink(...)
    if model.canCancel {
        Section {
            Button("Huỷ job", systemImage: "stop.circle", role: .destructive) { confirmingCancel = true }
        }
    }
}
```

### Hỏi lại, nhưng chỉ khi có gì để mất

"Đặt lại" xoá các ô người dùng đã sửa, và việc này không hoàn tác được, nên phải hỏi lại. Nhưng chưa sửa gì mà vẫn
hỏi thì phiền. `BuildViewModel.hasChanges` so giá trị đang có với giá trị ban đầu, và quyết định hai việc:

- Chưa sửa gì: nút "Đặt lại" mờ đi, vì không có gì để đặt lại.
- Đã sửa: bấm vào thì `confirmationDialog` hỏi lại.

`confirmationDialog` gắn vào chính nút. Trên iPhone nó trượt lên từ dưới; trên iPad nó mọc ra từ nút như một
popover. Hộp hỏi "Huỷ" khi vuốt dùng dạng `presenting:` để biết đang hỏi về job nào:

```swift
.confirmationDialog("Huỷ job này?", isPresented: isConfirmingCancel,
                    titleVisibility: .visible, presenting: jobToCancel) { job in
    Button("Huỷ job", role: .destructive) { Task { await model.perform(.cancel, on: job) } }
    Button("Không", role: .cancel) {}
}
```

## 4. Phản hồi và trạng thái

### Trạng thái không được nói hai điều trái nhau

Màn Log của job đang chờ từng hiện **cả** vòng xoay ("đang tải thêm") **lẫn** "Log trống" ("không có gì"). Đó là
hai trường hợp khác nhau, nên phải hiện khác nhau:

| Job | Chưa có dòng nào | Hiện |
| --- | --- | --- |
| Còn chạy hoặc đang chờ | log **sẽ** có | "Đang chờ log" kèm vòng xoay, không có vòng xoay thứ hai ở cuối |
| Đã xong | log **không bao giờ** có | "Log trống" |

### Thời gian tương đối phải tự cập nhật

`JobRow` ghi "3 phút trước". Dòng chỉ vẽ lại khi dữ liệu job đổi, nên nếu app để mở 10 phút mà job không đổi, dòng
vẫn ghi "3 phút trước". `TimelineView` cho dòng tự vẽ lại theo lịch:

```swift
TimelineView(.periodic(from: .now, by: isRecent ? 1 : 60)) { _ in
    Text(verbatim: metadata(now: .now))
}
```

Một cái bẫy: `TimelineView(.everyMinute) { context in … context.date … }`. `context.date` là **mốc của lịch** (với
lịch mỗi phút là đầu phút), không phải giờ hiện tại. Nó có thể sớm hơn giờ thật tới 59 giây, nên job vừa tạo
thành "sau 17 giây nữa". Vì vậy code dùng `Date.now`. Ngoài ra `LocaleFormat.relative` không bao giờ ghi thời điểm
trong tương lai: đồng hồ máy chủ nhanh hơn máy vài giây thì vẫn là "bây giờ" (test
`relativeTimeNeverPointsToTheFuture`).

Job dưới một phút tuổi ghi theo giây ("4 giây trước"), nên vẽ lại mỗi giây. Job cũ hơn chỉ cần vẽ lại mỗi phút,
nên một danh sách dài cũng không tốn pin. Job đang chạy đã có `TimelineView` mỗi giây từ trước để đếm thời gian
chạy.

## 5. Cho người dùng biết họ đang ở đâu

Khi đang lọc "Lỗi", nút lọc chỉ đổi từ icon rỗng sang icon tô đậm. Người dùng quay lại sau một lúc thì quên mất
mình đang lọc, và tưởng máy chủ mất job. Mail giải quyết bằng dòng chữ "Đã lọc theo: Chưa đọc". App thêm một dòng
ở đầu danh sách:

```
⊗ Đang lọc: Lỗi                                Bỏ lọc
```

`ActiveFilterRow` dùng `ViewThatFits`: chữ thường thì nút nằm cùng hàng; cỡ chữ trợ năng thì nút xuống dòng dưới,
không bóp chữ còn một cột hẹp. Nút dùng `.buttonStyle(.borderless)` để chỉ chữ "Bỏ lọc" là nút. Không có kiểu này
thì chạm vào bất kỳ đâu trên dòng cũng bỏ lọc.

## Chạy test

| Test | Kiểm tra |
| --- | --- |
| `ViewModelTests.swipeRetryAddsNewJobToList` | Vuốt "Chạy lại": job mới (đang chờ) có trong danh sách |
| `ViewModelTests.swipeCancelUpdatesRowState` | Vuốt "Huỷ": dòng thành "Đã huỷ" |
| `ViewModelTests.swipeActionErrorDoesNotLookLikeLoadError` | Máy chủ từ chối: `actionError` có, `errorMessage` không |
| `ViewModelTests.resetIsOnlyNeededAfterEditing` | `hasChanges` sai → đúng khi sửa → sai sau khi đặt lại |
| `LocaleFormatTests.relativeTimeNeverPointsToTheFuture` | Đồng hồ máy chủ nhanh 17 giây vẫn ra "bây giờ" |
| `CIAppUITests.testKeyboardDoneButtonClosesNumberPad` | Nút "Xong" đóng bàn phím số |
| `CIAppUITests.testFilterShowsOnlyFailedJobs` | Thêm: dòng "Đang lọc", bấm "Bỏ lọc" thì về tất cả |
| `CIAppUITests.testSwipeToRetryFromList` | Vuốt dòng, "Chạy lại", job mới lên đầu danh sách |
| `CIAppUITests.testSaveAndDeleteAPIKey` | Nút "Lưu vào Keychain" hiện ra sau khi gõ key |

Năm test đầu chạy được trên Windows:

```
swift test --package-path Packages/CIKit --filter "ViewModelTests|LocaleFormatTests"
```

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [BuildView.swift](../CIApp/Features/Build/BuildView.swift): `focusedField`, `nextTypedField(after:)`, `FormFieldRow`, thanh `.keyboard`, `confirmingReset`.
2. [SettingsSections.swift](../CIApp/Features/Settings/SettingsSections.swift): `APIKeySection`, `canSaveKey`.
3. [JobsViewModel+Actions.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel+Actions.swift): `perform(_:on:)`; `actingJobID`, `actionError` trong [JobsViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Jobs/JobsViewModel.swift).
4. [JobsView.swift](../CIApp/Features/Jobs/JobsView.swift): `.swipeActions`, `confirmationDialog`, `alert`; [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift): `JobSwipeActions`, `ActiveFilterRow`.
5. [JobDetailView.swift](../CIApp/Features/JobDetail/JobDetailView.swift): `actionsMenu`.
6. [LogView.swift](../CIApp/Features/JobDetail/LogView.swift): `overlay`; [JobComponents.swift](../CIApp/Features/Jobs/JobComponents.swift): `JobRow`, `isRecent`.

**Bài tập (làm được trên Windows):**

1. Trong `LocaleFormat.relative`, bỏ `min(…, 0)`. Chạy `swift test --package-path Packages/CIKit --filter LocaleFormatTests`: test nào đỏ, và chuỗi
   nó nhận được là gì?
2. Trong `JobsViewModel.perform(_:on:)`, ghi lỗi vào `errorMessage` thay vì `actionError`. Test nào đỏ? Trên app,
   người dùng sẽ thấy gì khi vuốt "Huỷ" một job vừa xong?
3. Đổi `hasChanges` thành luôn `true`. Test nào đỏ? Vì sao hỏi lại khi chưa sửa gì là phiền?

**Bài tập (cần Simulator):**

4. Bỏ `ToolbarItemGroup(placement: .keyboard)`. Chạy `testKeyboardDoneButtonClosesNumberPad`, rồi tự thử: mở ô
   `build_number`, làm sao để đóng bàn phím?
5. Thêm `role: .destructive` cho nút "Huỷ" khi vuốt. Vuốt một job đang chạy rồi bấm "Huỷ": dòng làm gì?

**Câu hỏi tự kiểm tra:**

1. Bàn phím số khác bàn phím chữ ở điểm nào mà bắt buộc phải có nút "Xong"?
2. Vì sao app Apple không đóng bàn phím khi chạm ra ngoài?
3. Vì sao nút bị mờ trong `Form` gây khó hiểu, và app giải quyết thế nào?
4. Vì sao vuốt và menu "…" phải gọi cùng một hàm `canCancel`?
5. Thao tác phá huỷ đặt ở đâu trong menu? Khi nào nên hỏi lại, khi nào không?
6. `context.date` của `TimelineView` là gì? Vì sao dùng nó cho thời gian tương đối thì sai?

<details>
<summary>Gợi ý trả lời</summary>

1. Bàn phím số không có phím Return, nên không có cách nào báo "gõ xong".
2. Chạm ra ngoài thường trúng một dòng, công tắc hay nút khác. Đóng bàn phím bằng cú chạm đó dễ bấm nhầm.
3. Nút mờ có cùng màu xám với chữ gợi ý của ô, nên không trông như nút. App chỉ hiện nút khi đã có chữ, và Return
   cũng lưu.
4. Để hai lối vào không bao giờ lệch nhau: không thể có chuyện vuốt cho huỷ mà menu thì không.
5. Ở cuối, trong nhóm riêng, màu đỏ. Hỏi lại khi việc đó làm mất dữ liệu và không hoàn tác được. Không hỏi khi
   chẳng có gì để mất (form chưa sửa thì nút mờ luôn).
6. Là mốc thời gian lịch chọn để vẽ (với `.everyMinute` là đầu phút), không phải giờ lúc đang vẽ. Nó có thể sớm
   hơn giờ thật tới 59 giây, nên job vừa tạo thành "sau … giây nữa".

</details>
