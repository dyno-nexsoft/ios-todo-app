# Lộ trình các bài còn phải làm

[← README](../README.md)

Cập nhật: 15/12/2026. Ký hiệu: ✅ chạy được trên Simulator và iPhone cài bằng Apple ID miễn phí · 🟡 chỉ chạy trên Simulator (iPhone thật cần tài khoản Apple Developer trả phí) · 🔑 cần tạo tài khoản dịch vụ ngoài.

## Đã xong, đang chờ CI (PR #11)

| Bài | Nội dung |
| --- | --- |
| 9 | Thông báo khi job xong, deep link `ciapp://`, push giả lập |
| 10 | Khoá app bằng Face ID |
| 11 | Widget, App Group, App Intents (Siri, Phím tắt) |
| 12 | Quét mã QR (VisionKit, Vision) |
| 13 | StoreKit 2: mục "Ủng hộ tác giả" |
| 14 | Live Activity, Dynamic Island |
| 15 | SwiftData: xem job và log khi mất mạng |
| 16 | Thống kê build ở tab Máy chủ (Swift Charts) |
| 17 | Tìm kiếm, lọc job, chia sẻ log (`.searchable`, `ShareLink`, `Transferable`) |
| 18 | Giao diện iPad (`NavigationSplitView`, size class) |
| 19 | Animation và haptics (`symbolEffect`, `contentTransition`, `sensoryFeedback`) |
| 20 | Vận hành app với Firebase: Crashlytics, Analytics, Remote Config (🔑 dự án Firebase `ciapp-bai-hoc`) |
| 21 | Chia module: package nội bộ `CIKit` (`CIShared`, `CIModels`, `CINetworking`, `CIFeatures`, `CIWidgetUI`), `public`/`package`/`internal`, test theo module (`swift test --package-path Packages/CIKit`) |
| 22 | Snapshot test so với ảnh mẫu (`ImageRenderer`, bộ so ảnh và đọc PNG tự viết trong module `CISnapshot`, ngưỡng sai lệch, ảnh mẫu tạo trên CI) và performance test (`measure(metrics:)`, ngưỡng thô, không đặt baseline trên CI) |
| 23 | Chạy nền (`BGAppRefreshTask`) và tìm job bằng Spotlight (Core Spotlight) |
| 24 | Tóm tắt log lỗi bằng AI trên máy (Foundation Models, `@Generable`); CI dùng bản giả vì Simulator trên máy ảo không có Apple Intelligence |
| 25 | Chuẩn bị phát hành: Privacy Manifest, `ITSAppUsesNonExemptEncryption`, fastlane (lane test, build_unsigned, screenshots chạy được ngay; beta, release viết sẵn), quy trình TestFlight và App Store (giải thích) |
| 26 | Swift Concurrency nâng cao: log trực tiếp bằng `AsyncStream` qua `actor` dùng chung (reentrancy), `withTaskGroup` có giới hạn số task, huỷ task và debounce ô tìm trong log, đồng hồ giả trong test |
| 27 | Widget tương tác: nút "Đã xem" (`Button(intent:)`, intent chạy trong tiến trình widget, `invalidatableContent`); control "Mở job CI" trong Trung tâm điều khiển (`ControlWidgetButton`, iOS 18, `if #available` trong `WidgetBundle`) |
| 28 | Bản địa hoá nâng cao: số nhiều trong String Catalog (`variations`, `substitutions`, luật CLDR), định dạng theo `Locale` của View (`LocaleFormat`, test với `Locale` cố định trên Windows), bố cục phải sang trái (RTL), ngôn ngữ giả gấp đôi độ dài; script kiểm tra bản dịch hiểu variations |
| 29 | Tối ưu theo số đo: đọc JSON 5 000 job từ khoảng 1,9 giây xuống 0,14 giây (Windows, debug) nhờ tự đọc ngày giờ định dạng cố định của máy chủ; thống kê nhanh hơn 5 lần; test so với cách cũ |
| 30 | Khôi phục trạng thái và Handoff: mỗi cửa sổ một `AppRouter`, `@SceneStorage` lưu tab, id job đang mở (JSON có phiên bản) và chữ tìm kiếm, bỏ qua an toàn bản lưu hỏng, của máy chủ khác, job đã xoá; Handoff màn chi tiết job bằng `NSUserActivity`, nhận chung đường với Spotlight và deep link; UI test dùng bản lưu giả lập |
| 31 | Tự viết Swift macro: `#URL("…")` kiểm tra URL lúc biên dịch, trả `URL` không optional (target `.macro` với swift-syntax, lỗi biên dịch tiếng Việt kèm đề xuất sửa, test bằng `assertMacroExpansion` với Swift Testing chạy trên Windows); CI và fastlane cần `-skipMacroValidation` |
| — | CI: kiểm tra đủ bản dịch tiếng Anh, bảng độ phủ code |

## Đang làm

Chưa có bài nào.

## Làm tiếp

Đã làm hết các bài làm được trên Windows (Bài 9–31). Còn vài việc nhỏ, không thành bài riêng:

- Bài 20: bật Crashlytics và tạo tham số Remote Config trên Firebase Console (xem [Firebase](firebase.md)).
- Bài 22: sau khi CI chạy xanh lần đầu, tải ảnh mẫu snapshot từ artifact rồi commit (xem [Snapshot test và performance test](snapshot-va-hieu-nang.md#quy-trình-ảnh-mẫu)).
- Bài 25: cân nhắc đổi sang product `FirebaseAnalyticsCore` (không kéo theo thư viện quảng cáo), chụp ảnh đúng cỡ App Store, viết trang chính sách quyền riêng tư (xem [Chuẩn bị phát hành](phat-hanh.md)).

Tiếp theo là các bài M ở dưới, khi có Mac.

## Không làm, hoặc chỉ giải thích

| Nội dung | Lý do |
| --- | --- |
| TipKit | Ít dùng trong thực tế |
| App Apple Watch | Để sau, xem bài M9 bên dưới |
| Push thật qua APNs, iCloud (CloudKit), Universal Links, Sign in with Apple | 🟡 Cần tài khoản trả phí: làm khi có, xem các bài M bên dưới |
| Bản đồ, vị trí (MapKit), HealthKit, Apple Pay | Không có chỗ dùng trong app theo dõi CI |

## Khi đã có Mac và tài khoản Apple Developer trả phí

Những bài này cần Mac (Xcode, Instruments) hoặc tài khoản Apple Developer (99 USD/năm), nên chưa làm được bây giờ.

### Bước 0: chuẩn bị

| Việc | Ghi chú |
| --- | --- |
| Cài Xcode, mở `CIApp.xcodeproj` sinh từ `project.yml` | Chạy app và test thẳng trên máy, không cần chờ CI |
| Đăng ký Apple Developer Program | Tạo App ID, bật các capability bên dưới |
| Ký app bằng chứng chỉ thật | Thay bản `.ipa` chưa ký và Sideloadly; CI ký bằng chứng chỉ để trong GitHub Secret (Fastlane `match`) |

### Các bài

| Bài | Nội dung | Công nghệ | Cần |
| --- | --- | --- | --- |
| M1 | Dùng Xcode thành thạo | Debugger, breakpoint, Xcode Previews, View Hierarchy, Memory Graph | Mac |
| M2 | Đo và tối ưu hiệu năng | Instruments: Time Profiler, Allocations, Leaks, SwiftUI, Hangs; tìm nguyên nhân bằng profiler thay vì tự chia nhỏ phép đo như Bài 29, đo lại bản release trên iPhone thật các chỗ Bài 29 đã tối ưu | Mac |
| M3 | Push thật | APNs (khoá `.p8`), Firebase Cloud Messaging, push cập nhật Live Activity và widget khi app đóng | Tài khoản trả phí |
| M4 | Universal Links | File `apple-app-site-association`, Associated Domains, mở `https://…` thẳng vào app | Tài khoản trả phí + tên miền |
| M5 | Đăng nhập | Sign in with Apple, Passkeys | Tài khoản trả phí |
| M6 | Đồng bộ iCloud | CloudKit, SwiftData đồng bộ giữa các máy | Tài khoản trả phí |
| M7 | Widget và App Group trên iPhone thật | Kiểm tra lại Bài 11, 14 trên máy thật (App Group cần đăng ký) | Tài khoản trả phí |
| M8 | Phát hành | Chạy lane `beta`, `release` đã viết sẵn ở Bài 25 ([Chuẩn bị phát hành](phat-hanh.md)): TestFlight, App Store Connect, StoreKit với sản phẩm thật, xét duyệt của Apple | Tài khoản trả phí |
| M9 | Mở rộng nền tảng | App Apple Watch, Mac (Catalyst hoặc SwiftUI macOS) | Mac |

Thứ tự gợi ý: M1 → M2 → M3 → M8 (phát hành sớm để học quy trình), các bài còn lại theo nhu cầu.
