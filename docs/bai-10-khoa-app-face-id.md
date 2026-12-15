# Bài 10: Khoá app bằng Face ID

[← Bài 9](bai-09-thong-bao-va-deep-link.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 11 →](bai-11-widget-va-app-intents.md)

Người khác cầm iPhone của bạn thì không xem được job và log. Rời app thì nội dung được che lại, mở lại app phải dùng Face ID (hoặc mật mã của iPhone) mới thấy tiếp.

Bật trong **Cài đặt → Bảo mật → Khoá bằng Face ID**. Lúc bật, app xác thực một lần để chắc người bật là chủ máy. Xác thực không thành công thì công tắc tự tắt lại. Mặc định công tắc **tắt**.

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Logic khoá/mở | `Packages/CIKit/Sources/CIFeatures/Lock/AppLock.swift` | Nhận các lần đổi `scenePhase`, quyết định khi nào che, khi nào khoá, khi nào mở |
| Face ID thật | `CIApp/Lock/BiometricAuthenticator.swift` | Gọi `LAContext` của framework LocalAuthentication |
| Face ID giả | `FakeAuthenticator` (trong `AppLock.swift`) | Trả kết quả định sẵn, cho UI test và unit test |
| Màn khoá | `CIApp/Lock/LockScreen.swift` | Nền đặc che toàn màn hình, nút **Mở khoá** |
| Nối vào app | `CIApp/App/RootView.swift` | Đọc `scenePhase`, đặt màn khoá đè lên nội dung |
| Công tắc | `CIApp/Features/Settings/SettingsView.swift` | `@AppStorage(AppLock.enabledKey)` (UserDefaults chuẩn, dùng chung một object với `AppLock`) |
| Câu hỏi quyền | `Config/CIApp-Info.plist` | `NSFaceIDUsageDescription` |

## `scenePhase`: app đang ở trạng thái nào

SwiftUI báo trạng thái của cửa sổ app qua `@Environment(\.scenePhase)`:

| Giá trị | Khi nào | App làm gì (khi đã bật khoá) |
| --- | --- | --- |
| `.active` | Đang dùng app | Bỏ lớp che. Đang khoá thì vẫn khoá |
| `.inactive` | Kéo Trung tâm điều khiển, mở trình chuyển app, hộp thoại Face ID đang hiện | Chỉ **che** nội dung |
| `.background` | Đã rời hẳn app (về màn hình chính, mở app khác) | **Khoá** |

Hai điều dễ sai:

1. **Phải che trước khi app vào nền.** Lúc bạn rời app, iOS chụp ảnh màn hình app để hiện trong trình chuyển app. Che muộn thì ảnh đó vẫn lộ nội dung. App che ngay ở `.inactive`, tức là trước `.background`.
2. **Không khoá ở `.inactive`.** Chính hộp thoại Face ID cũng làm app thành `.inactive`. Khoá ở đó thì mở khoá xong app lại tự khoá, lặp mãi. Vì vậy app chỉ khoá sau `.background`. Lúc đang chờ xác thực (`isAuthenticating`), app cũng không che chồng lên.

Màn khoá nằm **đè lên** nội dung (`.overlay`) chứ không thay thế nó. Mở khoá xong bạn vẫn ở đúng màn hình cũ, các ViewModel bên dưới không bị tạo lại. Trong lúc khoá, `.accessibilityHidden(true)` giấu nội dung bên dưới để VoiceOver không đọc.

## LocalAuthentication

```swift
let context = LAContext()
guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .unavailable }
let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
```

- `.deviceOwnerAuthentication`: Face ID (hoặc Touch ID), **tự lùi về mật mã** của iPhone khi không nhận ra khuôn mặt. Bản `.deviceOwnerAuthenticationWithBiometrics` thì không lùi về mật mã: đeo khẩu trang hay sai quá nhiều lần là người dùng bị khoá ngoài app.
- `canEvaluatePolicy` hỏi trước iPhone có xác thực được không. iPhone chưa đặt mật mã thì Face ID cũng không dùng được. Khi bật công tắc, app báo điều này và tắt công tắc lại. Nếu người dùng xoá mật mã **sau khi** đã bật khoá, nút **Mở khoá** mở luôn: không còn cách xác thực nào, giữ khoá thì người dùng không bao giờ vào lại được app.
- `NSFaceIDUsageDescription` trong Info.plist là câu iOS hiện khi hỏi quyền dùng Face ID ở lần đầu. **Thiếu khoá này mà gọi Face ID thì app bị dừng ngay (crash).**

### Swift 6: `LAContext` không `Sendable`

- **Tạo `LAContext` mới mỗi lần**, làm biến cục bộ trong hàm. Nó không bao giờ đi qua ranh giới giữa các actor, nên trình biên dịch không phải lo về data race. Giữ nó làm thuộc tính của một class `@MainActor` rồi gọi hàm `async` của nó là lỗi biên dịch kiểu "sending ... risks causing data races".
- **Dùng bản `async` của `evaluatePolicy`**, không dùng bản có closure `reply:`. iOS gọi closure đó trên một luồng riêng. Nếu viết closure trong View (`@MainActor`), Swift 6 suy ra closure cũng là `@MainActor`. Lúc chạy, Swift kiểm tra luồng, thấy sai và **crash**. Lỗi này hay gặp trên diễn đàn Apple, cả với `UNUserNotificationCenter` của Bài 9.
- `BiometricAuthenticator` là `struct` không gắn actor, giống `JobNotifier`. Hàm `async` của nó chạy ngoài main thread, còn `AppLock` (`@MainActor`) chỉ nhận về `AuthenticationResult`, một enum `Sendable`.

## Dependency Injection: Face ID thật và giả

`AppLock` chỉ biết protocol `AppAuthenticating`, không biết bản nào đang chạy:

```swift
protocol AppAuthenticating: Sendable {
    func authenticate(reason: String) async -> AuthenticationResult   // .success, .failure, .unavailable
}
```

`AppEnvironment.authenticator` chọn bản dùng lúc khởi động. Bình thường là `BiometricAuthenticator`. UI test mở app với `-fake-biometrics <giá trị>` (`LaunchArgument.fakeBiometrics`) thì dùng `FakeAuthenticator`:

| Giá trị | Kết quả |
| --- | --- |
| `match` | Lần nào cũng đúng |
| `nomatch` | Lần nào cũng sai |
| `matchOnce` | Lần đầu đúng (để bật được công tắc), các lần sau đều sai |

Cần bản giả vì Simulator trên CI chưa đăng ký khuôn mặt nào, gọi `LAContext` thật thì không bao giờ qua được. Trên Mac có thể bật **Features → Face ID → Enrolled** trong Simulator, nhưng CI không bấm menu được.

`FakeAuthenticator` là `actor`: nó nhớ đã trả tới kết quả nào (trạng thái thay đổi được) mà vẫn `Sendable`.

## Thử trên CI (Simulator)

- **Unit test** (`Packages/CIKit/Tests/CIFeaturesTests/AppLockTests.swift`, chạy cả trên Windows): công tắc tắt thì không làm gì, `.inactive` chỉ che, `.background` thì khoá, Face ID sai vẫn khoá, iPhone không còn mật mã thì mở, tắt công tắc lúc đang khoá thì mở, và giá trị của `-fake-biometrics`.
- **UI test** (`CIAppUITests/FaceIDLockTests.swift`):
  - `testUnlockWithMatchingFace` (`match`): bật công tắc → `XCUIDevice.shared.press(.home)` (app vào nền) → `app.activate()` (mở lại) → thấy màn khoá, chụp ảnh **18** (`docs/screenshots/18-khoa-app.png`) → bấm **Mở khoá** → về lại đúng tab Cài đặt.
  - `testWrongFaceKeepsAppLocked` (`matchOnce`): bật được công tắc, nhưng bấm **Mở khoá** hai lần đều sai: vẫn khoá, có lời nhắc thử lại.
  - `testEnablingFailsWithWrongFace` (`nomatch`): bật công tắc thì xác thực sai, công tắc tự tắt lại, rời app rồi quay lại không bị khoá.

Chức năng mặc định tắt, và `ServerStore.forLaunch` xoá công tắc mỗi lần UI test mở app, nên các test cũ không thấy màn khoá.

## Giới hạn

- Hộp thoại xác nhận (`confirmationDialog`) và bàn phím là cửa sổ riêng của hệ thống, nằm trên màn khoá. Đang mở chúng mà rời app thì ảnh trong trình chuyển app vẫn thấy chúng.
- Câu `NSFaceIDUsageDescription` mới có tiếng Việt. Dịch câu trong Info.plist cần thêm file `InfoPlist.xcstrings`.
- Face ID **thật** (`BiometricAuthenticator`, `LAContext`) chưa từng chạy trên CI: CI chỉ dùng `FakeAuthenticator`. Muốn thử thật thì cần iPhone thật (cài bằng Sideloadly, Apple ID miễn phí là đủ) hoặc Simulator trên Mac (**Features → Face ID → Enrolled**). Trên Windows chỉ chạy được logic `AppLock` bằng `swift test`.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [AppLock.swift](../Packages/CIKit/Sources/CIFeatures/Lock/AppLock.swift): ba hàm `scene…` (khi nào che, khi nào khoá), `unlock()`, và `FakeAuthenticator` ở cuối file.
2. [AppLockTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/AppLockTests.swift): mỗi test là một kịch bản `scenePhase`; đọc tên test như đọc đặc tả.
3. [BiometricAuthenticator.swift](../CIApp/Lock/BiometricAuthenticator.swift): `LAContext` là biến cục bộ, bản `async` của `evaluatePolicy`.
4. [AppEnvironment.swift](../CIApp/App/AppEnvironment.swift): `authenticator` chọn bản thật hay bản giả theo `-fake-biometrics`.
5. [RootView.swift](../CIApp/App/RootView.swift): `onChange(of: scenePhase)` gọi vào `AppLock`, `.overlay` màn khoá, `.accessibilityHidden`.
6. [FaceIDLockTests.swift](../CIAppUITests/FaceIDLockTests.swift): ba kịch bản `match`, `matchOnce`, `nomatch`.

**Bài tập:**

1. Phá để thấy vòng lặp khoá: trong `AppLock.sceneBecameInactive()`, thêm `isLocked = true`. Chạy `swift test --package-path Packages/CIKit --filter AppLockTests`.
   Gợi ý: `inactiveOnlyCovers` đỏ. Nghĩ xem trên iPhone thật chuyện gì xảy ra khi hộp thoại Face ID làm app thành `.inactive`.
2. Phá trường hợp không còn mật mã: trong `unlock()`, chuyển `.unavailable` sang cùng nhánh với `.failure`. Chạy lại `AppLockTests`.
   Gợi ý: `unavailableAuthenticationUnlocks` đỏ. Người dùng đã xoá mật mã iPhone thì còn cách nào vào lại app?
3. Mở rộng bản giả: thêm chế độ `failOnce` (lần đầu sai, sau đó đúng) vào `enum FakeBiometrics` trong `Packages/CIKit/Sources/CIShared/LaunchArgument.swift`, và nhánh tương ứng trong `FakeAuthenticator.init(_ mode:)`. Chạy `swift test --package-path Packages/CIKit --filter FakeAuthenticatorTests`.
   Gợi ý: trình biên dịch bắt `switch` thiếu nhánh trước; sau đó `modeNamesAreStable` đỏ cho tới khi bạn cập nhật danh sách tên. Viết thêm một test kiểu `repeatsLastResult` cho chế độ mới.
4. Bỏ khoá `NSFaceIDUsageDescription` khỏi `Config/CIApp-Info.plist` rồi push nhánh. Xem CI có bắt được không.
   Gợi ý: UI test dùng Face ID giả, không gọi `LAContext`, nên CI vẫn xanh. Lỗi chỉ lộ ra trên iPhone thật: đây là lý do có mục **Giới hạn**. Nhớ trả khoá lại.

**Tự kiểm tra:**

1. Vì sao app che nội dung ở `.inactive` nhưng chỉ khoá ở `.background`?
2. `.deviceOwnerAuthentication` khác `.deviceOwnerAuthenticationWithBiometrics` thế nào? App chọn cái nào, vì sao?
3. Vì sao `LAContext` được tạo mới mỗi lần, làm biến cục bộ, thay vì giữ làm thuộc tính?
4. Dependency Injection giúp gì cho test ở bài này? Nếu `AppLock` tự tạo `BiometricAuthenticator()` bên trong thì sao?
5. Vì sao màn khoá đặt bằng `.overlay` chứ không thay thế nội dung?
