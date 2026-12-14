# Kiến trúc

[← README](../README.md)

```
View (SwiftUI)  ──►  ViewModel (@Observable)  ──►  any CIAPI (protocol)
                                                     ├─ HTTPCIClient   máy chủ thật (URLSession + async/await)
                                                     └─ DemoCIServer   máy chủ giả lập (actor), dùng cho demo, UI test, Preview
```

- **MVVM**: View chỉ hiển thị; dữ liệu và logic tải trang, gộp trang, polling log nằm trong ViewModel.
- **Dependency Injection**: ViewModel nhận `any CIAPI` qua `init`. Unit test truyền máy chủ giả vào, không cần mạng.
- **Mua trong app**: `TipStore` (`@MainActor @Observable`) bọc StoreKit 2, tạo một lần khi app khởi động và đặt vào Environment giống `ServerStore`. Logic trạng thái nằm riêng trong `TipState` để test không cần StoreKit. Xem [Mua trong app (StoreKit 2)](storekit.md).
- **Bảo mật**: API key nằm trong **Keychain**, gửi qua header `X-API-Key`, không bao giờ nằm trong URL. Chứng chỉ tự ký chỉ được chấp nhận khi dấu vân tay khớp với cái người dùng đã đồng ý (TOFU, giống SSH).

## Cấu trúc thư mục

```
CIApp.xcodeproj              ← project Xcode hoàn chỉnh (Mac: mở là chạy)
project.yml                  ← cấu hình project dạng văn bản (XcodeGen), sửa được trên Windows
Config/CIApp-Info.plist      ← App Transport Security (cho phép gọi máy trong mạng nội bộ), URL scheme ciapp://
Config/Products.storekit     ← cửa hàng giả của StoreKit (3 gói ủng hộ) cho Simulator và test
CIApp/
  App/                       ← CIApp (điểm khởi động), RootView (tab), ServerStore (kết nối, API key),
                               AppRouter (tab và màn hình đang mở),
                               AppConfig (tên Keychain, URL, thời gian làm mới…)
  Shared/                    ← dùng chung với UI test: LaunchArgument, AccessibilityID, AppTab, DeepLink, TipProduct
  Networking/                ← CIAPI, HTTPCIClient, TrustDelegate, KeychainStore, JSONValue, CIDate…
  Models/                    ← Job, ServerInfo, LogBuffer, JobList, BuildForm
  Demo/DemoCIServer.swift    ← máy chủ giả lập và dữ liệu mẫu
  Notifications/             ← JobWatcher (theo dõi job), JobNotifier (thông báo, delegate)
  Tips/                      ← TipStore (StoreKit 2: tải gói, mua, Transaction.updates), TipState (logic)
  Features/                  ← Onboarding, Jobs, JobDetail (+ Log), Build, Status, Settings
  DesignSystem/              ← token màu/khoảng cách/cỡ chữ (Tokens), SectionHeader
  Resources/                 ← Assets, Localizable.xcstrings (vi + en)
CIAppTests/                  ← unit test (Swift Testing), có máy chủ giả bằng URLProtocol
CIAppUITests/                ← UI test luồng chính, chụp màn hình, kiểm tra trợ năng
Package.swift, SwiftPMShims/ ← chạy unit test phần logic bằng `swift test` trên Windows/Linux
.swiftformat, .swiftlint.yml ← quy tắc định dạng và kiểm tra code
.github/workflows/           ← lint.yml (Linux), ci.yml (macOS), release.yml
```

## Đa ngôn ngữ

Ngôn ngữ gốc là **tiếng Việt** (chuỗi viết thẳng trong code). Bản dịch nằm trong `CIApp/Resources/Localizable.xcstrings`. Thêm một chuỗi mới vào giao diện thì phải thêm bản dịch tiếng Anh vào file này. Dữ liệu từ máy chủ (tên action, log, mô tả tham số) hiển thị nguyên văn bằng `Text(verbatim:)`. Trên iPhone, đổi ngôn ngữ riêng cho app ở **Cài đặt → CI → Ngôn ngữ**.
