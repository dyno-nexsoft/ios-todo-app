# Bài 8: App iOS cho máy chủ CI (REST API, MVVM, Keychain)

[← Bài 7](bai-07-da-ngon-ngu-va-tro-nang.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 9 →](bai-09-thong-bao-va-deep-link.md)

App Todo được thay bằng một app thật: xem và điều khiển máy chủ build qua REST API `/api/v1`. Đây là nền cho mọi bài sau:
gọi mạng bằng `async/await`, giải mã JSON "đời thực", MVVM với Dependency Injection, máy chủ giả để test và demo, và bảo mật
(API key trong Keychain, chứng chỉ tự ký). Chức năng từng tab: [Chức năng](chuc-nang.md). Cấu trúc thư mục: [Kiến trúc](kien-truc.md).

## Gọi mạng

| Việc | Code |
| --- | --- |
| Hợp đồng của máy chủ: mỗi endpoint một hàm `async throws` | `protocol CIAPI` trong [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift) |
| Client thật: `URLSession` + `async/await`, header API key, ánh xạ lỗi HTTP thành `CIError` | [HTTPCIClient.swift](../Packages/CIKit/Sources/CINetworking/HTTPCIClient.swift) |
| Kiểm tra địa chỉ người dùng nhập (thiếu `https://`, có khoảng trắng…) | [ServerAddress.swift](../Packages/CIKit/Sources/CINetworking/ServerAddress.swift) |
| Log chạy trực tiếp: hỏi lại theo **byte offset**, chỉ nhận phần mới | `log(id:offset:)`, [LogBuffer.swift](../Packages/CIKit/Sources/CIModels/LogBuffer.swift) (giữ ký tự UTF-8 bị cắt đôi cho lần sau) |
| Máy chủ giả: `actor` giữ dữ liệu mẫu, đổi trạng thái theo thời gian | [DemoCIServer.swift](../Packages/CIKit/Sources/CINetworking/DemoCIServer.swift) |

## Giải mã JSON thật

- Tên trường kiểu `snake_case` → `CodingKeys` (`created_at` → `createdAt`) trong [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift).
- Thời gian có 6 chữ số phần lẻ của giây, `ISO8601DateFormatter` không đọc được → tự viết [CIDate.swift](../Packages/CIKit/Sources/CIModels/CIDate.swift).
- Trạng thái lạ không làm hỏng cả danh sách → `JobState.unknown(String)` ([Bài 1](bai-01-swift-co-ban.md)).
- Dữ liệu không cố định cấu trúc (tham số job, tài liệu OpenAPI) → enum [JSONValue.swift](../Packages/CIKit/Sources/CIModels/JSONValue.swift).
- Form ở tab Build **dựng từ `openapi.json`** của máy chủ: [BuildForm.swift](../Packages/CIKit/Sources/CIModels/BuildForm.swift). Máy chủ thêm tham số thì app tự có ô nhập mới.
  Cách form và ô API key dùng bàn phím (nút "Xong" trên bàn phím số, Return chuyển ô hay lưu key, `@FocusState`)
  nằm ở [Bài 33](bai-33-trai-nghiem-kieu-apple.md).

## Bảo mật

- API key chỉ nằm trong **Keychain** ([KeychainStore.swift](../CIApp/Networking/KeychainStore.swift)) và trong header của request; không bao giờ trong URL, log, UserDefaults.
- Máy chủ trong mạng nội bộ thường dùng chứng chỉ tự ký. [TrustDelegate.swift](../Packages/CIKit/Sources/CINetworking/TrustDelegate.swift)
  làm theo kiểu **tin cậy lần đầu** (TOFU, giống SSH): lần đầu hiện dấu vân tay SHA-256 để người dùng xác nhận, các lần sau
  chỉ chấp nhận đúng dấu vân tay đó.
- App Transport Security cho phép mạng nội bộ (`NSAllowsLocalNetworking` trong [CIApp-Info.plist](../Config/CIApp-Info.plist)), không mở toàn bộ HTTP.
- Repo public: không có địa chỉ máy chủ hay tên máy thật trong code; dữ liệu mẫu dùng tên chung chung.

## CI kiểm chứng thế nào

| Test | Chạy ở | Kiểm tra |
| --- | --- | --- |
| [HTTPCIClientTests.swift](../Packages/CIKit/Tests/CINetworkingTests/HTTPCIClientTests.swift) | Windows + CI | client HTTP **thật** với `StubURLProtocol` thay mạng: query, header API key, body, lỗi máy chủ |
| [NetworkingTests.swift](../Packages/CIKit/Tests/CINetworkingTests/NetworkingTests.swift), [ModelTests.swift](../Packages/CIKit/Tests/CIModelsTests/ModelTests.swift) | Windows + CI | địa chỉ máy chủ, giải mã JSON, thời gian |
| `BuildFormTests`, `ViewModelTests` trong [FeatureTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/FeatureTests.swift) | Windows + CI | form từ OpenAPI, ViewModel với máy chủ giả |
| [CIAppUITests.swift](../CIAppUITests/CIAppUITests.swift) | CI | kết nối demo, xem job lỗi, lọc, huỷ, build, lưu/xoá API key, ngắt kết nối; nút "Xong" đóng bàn phím số (`testKeyboardDoneButtonClosesNumberPad`, Bài 33) |
| Ảnh `01`–`07` | CI | các màn chính |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [CIAPI.swift](../Packages/CIKit/Sources/CINetworking/CIAPI.swift): danh sách endpoint, `CIError`.
2. [Job.swift](../Packages/CIKit/Sources/CIModels/Job.swift) và [CIDate.swift](../Packages/CIKit/Sources/CIModels/CIDate.swift): `Codable`, `CodingKeys`, thời gian.
3. [HTTPCIClient.swift](../Packages/CIKit/Sources/CINetworking/HTTPCIClient.swift): dựng request, đọc response, ánh xạ lỗi.
4. [HTTPCIClientTests.swift](../Packages/CIKit/Tests/CINetworkingTests/HTTPCIClientTests.swift): test client thật mà không cần mạng.
5. [DemoCIServer.swift](../Packages/CIKit/Sources/CINetworking/DemoCIServer.swift): `actor`, dữ liệu mẫu.
6. [ServerStore.swift](../CIApp/App/ServerStore.swift) và [KeychainStore.swift](../CIApp/Networking/KeychainStore.swift): chọn máy chủ thật hay demo, lưu API key.
7. [TrustDelegate.swift](../Packages/CIKit/Sources/CINetworking/TrustDelegate.swift): TOFU.

**Bài tập:**

1. Trong `Job.CodingKeys`, đổi `case createdAt = "created_at"` thành `"createdAt"`, chạy
   `swift test --package-path Packages/CIKit --filter CINetworkingTests`. Test nào đỏ, thông báo lỗi giải mã nói gì?
   Gợi ý: `CIError.decoding` mang theo mô tả của `DecodingError`.
2. Thêm vào `HTTPCIClientTests` một test: proxy trước máy chủ trả `502` với body là trang HTML (không phải JSON lỗi). App báo lỗi gì?
   Gợi ý: dựa theo `mapsServerErrors`; đọc `CIError.fromResponse` để đoán `code` mong đợi trước khi chạy.
3. Thêm một job mẫu mới vào `DemoCIServer` (ví dụ job bị huỷ vì hết giờ, `timedOut = true`). Push và xem ảnh `02-danh-sach-job`.
   Gợi ý: số job thay đổi thì `ViewModelTests.loadsFirstPageThenMore` (48 job) cũng phải sửa.
4. Đọc [ServerAddress.swift](../Packages/CIKit/Sources/CINetworking/ServerAddress.swift) và thêm một trường hợp địa chỉ sai vào
   test `@Test(arguments: ["", "   ", "a b", "https://"])` của `NetworkingTests`.
   Gợi ý: thử `"ftp://may-chu"`; kết quả có đúng như bạn nghĩ không?

**Tự kiểm tra:**

1. Vì sao ViewModel nhận `any CIAPI` thay vì `HTTPCIClient`?
2. `URLProtocol` giả giúp test cái gì mà máy chủ giả (`DemoCIServer`) không test được?
3. Vì sao API key không được nằm trong URL?
4. TOFU bảo vệ khỏi tấn công nào, và không bảo vệ được lúc nào?
5. Vì sao `DemoCIServer` là `actor`?
