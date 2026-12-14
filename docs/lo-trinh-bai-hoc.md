# Lộ trình các bài còn phải làm

[← README](../README.md)

Cập nhật: 14/12/2026. Ký hiệu: ✅ chạy được trên Simulator và iPhone cài bằng Apple ID miễn phí · 🟡 chỉ chạy trên Simulator (iPhone thật cần tài khoản Apple Developer trả phí) · 🔑 cần tạo tài khoản dịch vụ ngoài.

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
| — | CI: kiểm tra đủ bản dịch tiếng Anh, bảng độ phủ code |

## Đang làm

| Bài | Nội dung | Công nghệ | |
| --- | --- | --- | --- |
| 16 | Thống kê build ở tab Máy chủ | Swift Charts, Audio Graph cho VoiceOver | ✅ |
| 17 | Tìm kiếm, lọc job, chia sẻ log | `.searchable`, `searchScopes`, `ShareLink`, `Transferable` | ✅ |

## Làm tiếp, theo thứ tự

Bài nào xong là mở bài kế, không chờ CI. Luôn giữ khoảng 2 bài chạy song song.

| Bài | Nội dung | Công nghệ | | Ghi chú |
| --- | --- | --- | --- | --- |
| 18 | Giao diện iPad | `NavigationSplitView`, size class, xoay ngang | ✅ | Danh sách job bên trái, chi tiết và log bên phải |
| 19 | Animation và haptics | `withAnimation`, `matchedGeometryEffect`, `sensoryFeedback` | ✅ | Thấy rõ trong video UI test |
| 20 | Vận hành app với Firebase | Crashlytics (báo crash), Analytics, Remote Config (feature flag, ép cập nhật) | 🔑 | Dự án Firebase riêng cho bài học; `GoogleService-Info.plist` để trong GitHub Secret, không commit; bọc sau protocol để `swift test` trên Windows vẫn chạy |
| 21 | Chia module | Swift Package nội bộ (Models, Networking, DesignSystem…) | ✅ | Chỉ làm khi không còn bài nào chờ gộp, vì đụng gần hết các file |
| 22 | Kiểm tra giao diện và hiệu năng | Snapshot test so với ảnh mẫu, performance test (`measure`) thay cho Instruments | ✅ | Làm khi giao diện đã ổn định |
| 23 | Chạy nền và tìm kiếm hệ thống | `BGAppRefreshTask`, Spotlight (Core Spotlight) | ✅ | Simulator chỉ kích hoạt tác vụ nền qua trình gỡ lỗi, khó kiểm trên CI |
| 24 | AI trên máy | Foundation Models: tóm tắt log lỗi | ✅ nếu máy hỗ trợ Apple Intelligence | Cần kiểm tra Simulator trên CI có hỗ trợ không |
| 25 | Chuẩn bị phát hành | Privacy Manifest, Fastlane, quy trình TestFlight (giải thích) | ✅ / 🟡 (TestFlight) | |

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
| M2 | Đo và tối ưu hiệu năng | Instruments: Time Profiler, Allocations, Leaks, SwiftUI, Hangs | Mac |
| M3 | Push thật | APNs (khoá `.p8`), Firebase Cloud Messaging, push cập nhật Live Activity và widget khi app đóng | Tài khoản trả phí |
| M4 | Universal Links | File `apple-app-site-association`, Associated Domains, mở `https://…` thẳng vào app | Tài khoản trả phí + tên miền |
| M5 | Đăng nhập | Sign in with Apple, Passkeys | Tài khoản trả phí |
| M6 | Đồng bộ iCloud | CloudKit, SwiftData đồng bộ giữa các máy | Tài khoản trả phí |
| M7 | Widget và App Group trên iPhone thật | Kiểm tra lại Bài 11, 14 trên máy thật (App Group cần đăng ký) | Tài khoản trả phí |
| M8 | Phát hành | TestFlight, App Store Connect, StoreKit với sản phẩm thật, xét duyệt của Apple | Tài khoản trả phí |
| M9 | Mở rộng nền tảng | App Apple Watch, Mac (Catalyst hoặc SwiftUI macOS) | Mac |

Thứ tự gợi ý: M1 → M2 → M3 → M8 (phát hành sớm để học quy trình), các bài còn lại theo nhu cầu.
