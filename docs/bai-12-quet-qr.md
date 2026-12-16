# Bài 12: Quét mã QR để kết nối máy chủ

[← Bài 11](bai-11-widget-va-app-intents.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 13 →](bai-13-storekit.md)

Gõ địa chỉ máy chủ trên bàn phím iPhone dễ sai. Màn **Kết nối** có thêm hai cách điền địa chỉ bằng mã QR:

| Nút | Khi nào hiện | Dùng |
| --- | --- | --- |
| **Quét mã QR** | iPhone có camera hỗ trợ (chip A12 trở lên) và người dùng không chặn quyền camera | Camera, framework **VisionKit** |
| **Chọn ảnh có mã QR** | Luôn luôn (kể cả Simulator, vốn không có camera) | **PhotosPicker** chọn ảnh, framework **Vision** tìm mã QR trong ảnh |

Quét được thì app **điền địa chỉ vào ô**, rồi dừng. Người dùng xem lại địa chỉ và tự bấm **Kết nối**. App không tự kết nối, vì mã QR có thể do người khác dán lên.

## Mã QR chứa gì

Mã QR chỉ là một đoạn chữ. App nhận hai dạng:

| Nội dung | Ví dụ |
| --- | --- |
| Địa chỉ máy chủ, viết như khi gõ tay | `https://ten-may.local`, `ten-may.local:8443`, `192.168.1.10:8080` |
| Deep link kết nối | `ciapp://connect?server=ten-may.local:8443` |

Deep link `ciapp://connect` cũng mở được **từ ngoài app** (chạm vào link trong Ghi chú, Safari, hay quét bằng app Camera của iPhone), giống các link của [Bài 9](bai-09-thong-bao-va-deep-link.md). App đang kết nối máy chủ khác thì link mở tab **Cài đặt**: bấm **Ngắt kết nối**, màn Kết nối hiện ra với địa chỉ đã điền sẵn.

Nội dung khác bị từ chối kèm câu giải thích: mã Wi-Fi, email, số điện thoại, link `https://` có tên đăng nhập và mật khẩu, link `ciapp://job/…`…

### Vì sao không đưa API key vào mã QR

API key cho phép build, huỷ và chạy lại job. App chỉ lưu nó trong **Keychain** (xem [Kiến trúc](kien-truc.md)). Mã QR và URL thì không giữ được bí mật:

- mã QR dán trên tường hay chiếu trong cuộc họp thì ai đi qua cũng chụp được;
- URL nằm lại trong lịch sử Safari, Ghi chú, tin nhắn, ảnh chụp màn hình, và được đồng bộ lên iCloud;
- app nào cũng mở được link `ciapp://…`, nên một trang web lạ có thể gửi link chứa key giả để app dùng key của kẻ khác.

Vì vậy link `ciapp://connect` **chỉ chứa địa chỉ**. Tham số khác trong link, kể cả thứ trông như API key, đều bị bỏ qua. API key vẫn nhập tay trong **Cài đặt**.

## Tạo mã QR cho máy chủ của bạn

Trên máy tính có `qrencode` (macOS: `brew install qrencode`, Ubuntu: `sudo apt install qrencode`):

```
# Ảnh PNG: mở trên màn hình rồi quét, hoặc gửi ảnh sang iPhone và chọn bằng "Chọn ảnh có mã QR"
qrencode -o ci-qr.png "ciapp://connect?server=ten-may.local:8443"

# In thẳng mã QR ra cửa sổ dòng lệnh
qrencode -t ANSIUTF8 "ciapp://connect?server=ten-may.local:8443"
```

Không cài được gì thì dùng trang tạo mã QR bất kỳ: chọn loại **Văn bản** hoặc **URL**, dán đoạn chữ trên vào. Vì mã chỉ chứa địa chỉ, không có bí mật nào bị lộ cho trang đó.

Địa chỉ có ký tự đặc biệt (`&`, `=`, `+`, `#`) thì mã hoá theo kiểu URL (ví dụ `%26`), hoặc chỉ ghi địa chỉ không kèm `ciapp://`.

## Code

| File | Làm gì |
| --- | --- |
| `Packages/CIKit/Sources/CIFeatures/Onboarding/ServerQRCode.swift` | Logic thuần: đổi nội dung mã QR thành địa chỉ, hoặc báo lỗi |
| `CIApp/Features/Onboarding/QRScannerView.swift` | Bọc `DataScannerViewController` (UIKit) bằng `UIViewControllerRepresentable` |
| `CIApp/Features/Onboarding/QRImageReader.swift` | Tìm mã QR trong ảnh bằng `VNDetectBarcodesRequest` |
| `CIApp/Features/Onboarding/ConnectView.swift` | Hai nút, sheet camera, PhotosPicker |
| `Packages/CIKit/Sources/CIShared/DeepLink.swift`, `Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift` | Link `ciapp://connect?server=…`, giữ địa chỉ chờ màn Kết nối điền vào |
| `Config/CIApp-Info.plist` | `NSCameraUsageDescription`: câu iOS hiện khi hỏi quyền camera. Thiếu khoá này mà mở camera thì iOS tắt app |

PhotosPicker **không cần quyền Thư viện ảnh**: bộ chọn ảnh chạy ngoài app, app chỉ nhận đúng ảnh người dùng chọn.

### Swift 6: ai chạy trên luồng nào

Mỗi framework có yêu cầu riêng về luồng. Xem khai báo trong SDK hoặc tài liệu Apple trước khi viết, đừng đoán:

- **VisionKit**: `DataScannerViewController` và `DataScannerViewControllerDelegate` đều khai báo `@MainActor`. Vì vậy `Coordinator` (object nhận delegate) cũng gắn `@MainActor`. Ngược lại, delegate thông báo của Bài 9 được iOS gọi ngoài main thread nên **không** gắn `@MainActor`.
- **Vision**: `VNImageRequestHandler.perform` chạy đồng bộ và tốn vài trăm mili giây. Gọi trên main thread thì giao diện bị đứng. `QRImageReader.readQRCodes(in:)` chạy nó trong `Task.detached`. Các object của Vision không `Sendable`, nên chúng được tạo và dùng trong cùng một hàm. Chỉ `Data` (ảnh) đi vào và `[String]` (nội dung mã) đi ra.
- **PhotosPicker**: closure `label` là `@Sendable`, nên trong đó chỉ có nội dung cố định. Vòng quay "đang đọc ảnh" (phụ thuộc `@State`) đặt ở `.overlay` bên ngoài.

### Vision trên Simulator

Trên iOS Simulator, các phiên bản thuật toán (revision) mới của `VNDetectBarcodesRequest` có thể báo lỗi "Could not create inference context", hoặc chạy được mà không thấy mã nào. Simulator không có Neural Engine như iPhone. `QRImageReader` thử lần lượt từ revision mới nhất về cũ nhất, và dừng ở revision đầu tiên tìm được mã. Trên iPhone thật, revision mới nhất đọc được ngay ở lần thử đầu.

## Thử trên CI (Simulator)

- **Unit test, chạy cả trên Windows** (`Packages/CIKit/Tests/CIFeaturesTests/ServerQRCodeTests.swift`): nội dung hợp lệ và không hợp lệ (`ServerQRCodeTests`: `acceptsServerAddress`, `rejectsOtherContent`…), link `ciapp://connect` dựng rồi phân tích lại (`ConnectLinkTests`), router (`ConnectLinkRouterTests`).
- **Unit test, chỉ chạy trên CI** (`CIAppTests/QRImageReaderTests.swift`): tạo ảnh mã QR bằng Core Image (`CIFilter.qrCodeGenerator`), đọc lại bằng `QRImageReader`, nội dung phải khớp. File này nằm trong `CIAppTests/` (cần Vision và Core Image), không thuộc package `CIKit`.
- **UI test** (`CIAppUITests/QRConnectTests.swift`, `testConnectLinkFillsAddress`): mở `ciapp://connect?server=demo.local` bằng `XCUIApplication.open(_:)`, kiểm tra ô địa chỉ đã điền `demo.local` và có nút mã QR, chụp ảnh 21 (`docs/screenshots/21-quet-qr.png`). Simulator không có camera nên chỉ thấy nút **Chọn ảnh có mã QR**.

## Giới hạn

| Việc | Windows | CI (Simulator) | Cần thêm |
| --- | :---: | :---: | --- |
| Đọc nội dung mã QR thành địa chỉ, link `ciapp://connect`, router | `swift test` | có | |
| Tìm mã QR trong ảnh (Vision) | | `QRImageReaderTests` | |
| Link `ciapp://connect` điền ô địa chỉ | | UI test, ảnh 21 | |
| Quét bằng camera (VisionKit, nút **Quét mã QR**) | | không (Simulator không có camera) | iPhone thật chip A12 trở lên, cài bằng Sideloadly là đủ |

Phần camera (`QRScannerView`) chưa có test tự động nào: chỉ kiểm tra được bằng tay trên iPhone thật.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [ServerQRCode.swift](../Packages/CIKit/Sources/CIFeatures/Onboarding/ServerQRCode.swift): `serverAddress(from:)`, `validated(_:)` và các ký tự bị cấm, `ParseError`.
2. [ServerQRCodeTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/ServerQRCodeTests.swift): danh sách mã QR hợp lệ và không hợp lệ, đọc như đặc tả.
3. [DeepLink.swift](../Packages/CIKit/Sources/CIShared/DeepLink.swift): nhánh `connect` (chỉ đọc `server`) và `queryValueAllowed`.
4. [AppRouter.swift](../Packages/CIKit/Sources/CIFeatures/Navigation/AppRouter.swift): `pendingServerAddress`, và vì sao đang kết nối thì mở tab Cài đặt.
5. [QRImageReader.swift](../CIApp/Features/Onboarding/QRImageReader.swift): `Task.detached`, thử revision từ mới về cũ.
6. [QRScannerView.swift](../CIApp/Features/Onboarding/QRScannerView.swift) và [ConnectView.swift](../CIApp/Features/Onboarding/ConnectView.swift): `UIViewControllerRepresentable`, `Coordinator` `@MainActor`, `PhotosPicker`.

**Bài tập:**

1. Phá kiểm tra mật khẩu trong URL: trong `ServerQRCode.swift`, bỏ `"@"` khỏi `forbiddenCharacters`. Chạy `swift test --package-path Packages/CIKit --filter ServerQRCodeTests`.
   Gợi ý: xem tham số nào của `rejectsOtherContent` đỏ. `URLComponents` đọc `user:pass@ci.local` ra host là gì?
2. Phá ảnh có nhiều mã: trong `serverAddress(fromAnyOf:)`, bỏ vòng `for` và trả luôn `try serverAddress(from: first)`. Chạy lại `ServerQRCodeTests`.
   Gợi ý: `picksFirstValidAddressAmongCodes` đỏ. Ảnh chụp tấm áp phích có thể chứa cả mã Wi-Fi lẫn mã máy chủ.
3. Mở rộng: từ chối địa chỉ `http://` (chỉ nhận `https://` hoặc không ghi scheme). Thêm `"http://ci.local"` vào `rejectsOtherContent` (test đỏ), rồi sửa `validated(_:)` cho xanh.
   Gợi ý: sửa danh sách `["http", "https"]`. Sau đó `acceptsServerAddress` sẽ đỏ ở tham số `http://192.168.1.10:8080/api/v1`: quyết định giữ hay bỏ tham số đó, và nghĩ xem máy chủ trong mạng nội bộ thường chạy `http` hay `https`.
4. Đổi địa chỉ trong UI test: trong `CIAppUITests/QRConnectTests.swift`, thay `"demo.local"` (cả hai chỗ) bằng `"ten-may.local:8443"`. Push nhánh, xem ảnh `21-quet-qr` trong PR.
   Gợi ý: dấu `:` đi qua `DeepLink.url` được mã hoá thế nào? `ConnectLinkTests.roundTrips` đảm bảo điều gì?

**Tự kiểm tra:**

1. Vì sao quét được mã QR thì app chỉ điền địa chỉ mà không tự bấm Kết nối?
2. Vì sao link `ciapp://connect` không bao giờ chứa API key?
3. `DataScannerViewController` cần `@MainActor`, còn `VNImageRequestHandler.perform` lại phải chạy ngoài main thread. Code xử lý hai yêu cầu đó thế nào?
4. Vì sao `PhotosPicker` không cần xin quyền Thư viện ảnh, còn camera thì cần `NSCameraUsageDescription`?
