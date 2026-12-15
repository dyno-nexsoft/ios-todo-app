# Lộ trình bài học

[← README](../README.md)

Cập nhật: 15/12/2026. Ký hiệu: ✅ chạy được trên Simulator và iPhone cài bằng Apple ID miễn phí · 🟡 chỉ chạy trên Simulator (iPhone thật cần tài khoản Apple Developer trả phí) · 🔑 cần tạo tài khoản dịch vụ ngoài.

## Học lại từ đầu

Mỗi bài có một file `docs/bai-NN-….md` (bấm số bài ở bảng dưới). Cuối mỗi file có mục **Tự học lại bài này**: thứ tự đọc code, bài tập làm được trên Windows (sửa code rồi xem test hoặc ảnh CI nào đổi) và câu hỏi tự kiểm tra. Học theo thứ tự: bài sau dùng lại những gì bài trước dựng.

Trước khi bắt đầu: cài Swift cho Windows để chạy test phần logic ([Chạy unit test trên Windows](test-tren-windows.md)), SwiftFormat và SwiftLint ([Lint và định dạng](lint-va-dinh-dang.md)), đọc [Quy trình làm việc và CI](quy-trinh-ci.md). Tài liệu chung: [Chức năng](chuc-nang.md), [Kiến trúc](kien-truc.md), [Cài lên iPhone](cai-len-iphone.md).

## Đã học

### Phần 1: Nền tảng (app Todo, rồi app CI)

| Bài | Nội dung |
| --- | --- |
| [1](bai-01-swift-co-ban.md) | Swift cơ bản: `struct`/`class`, optional, enum có giá trị kèm theo, protocol, closure, `throws` |
| [2](bai-02-swiftui-co-ban.md) | SwiftUI cơ bản: View, modifier, `@State`, `@Binding`, `List`, `NavigationStack`, `sheet` (app Todo) |
| [3](bai-03-luu-du-lieu.md) | Lưu dữ liệu: SwiftData (`@Model`, `@Query`), UserDefaults (`@AppStorage`), Keychain |
| [4](bai-04-mvvm-va-test.md) | MVVM và test: logic tách khỏi View, `@Observable`, Dependency Injection, Swift Testing, UI test |
| [5](bai-05-he-sinh-thai-va-ci.md) | Hệ sinh thái iOS và học không cần Mac: target, XcodeGen, GitHub Actions, Simulator, ảnh chụp, `.ipa` chưa ký |
| [6](bai-06-khung-app-design-system.md) | Khung app: design token, `TabView`, chế độ màu (`@AppStorage`), Dark Mode, Dynamic Type |
| [7](bai-07-da-ngon-ngu-va-tro-nang.md) | Đa ngôn ngữ (String Catalog, tiếng Việt gốc, tiếng Anh) và trợ năng (VoiceOver, tương phản, audit tự động) |
| [8](bai-08-app-ci-rest-api.md) | App cho máy chủ CI: REST API với `async/await`, giải mã JSON thật, form từ OpenAPI, máy chủ giả `actor`, Keychain, chứng chỉ tự ký (TOFU) |

### Phần 2: Tính năng của hệ thống iOS

| Bài | Nội dung |
| --- | --- |
| [9](bai-09-thong-bao-va-deep-link.md) | Thông báo khi job xong, deep link `ciapp://`, push giả lập |
| [10](bai-10-khoa-app-face-id.md) | Khoá app bằng Face ID |
| [11](bai-11-widget-va-app-intents.md) | Widget, App Group, App Intents (Siri, Phím tắt) |
| [12](bai-12-quet-qr.md) | Quét mã QR (VisionKit, Vision) |
| [13](bai-13-storekit.md) | StoreKit 2: mục "Ủng hộ tác giả" |
| [14](bai-14-live-activities.md) | Live Activity, Dynamic Island |
| [15](bai-15-swiftdata-offline.md) | SwiftData: xem job và log khi mất mạng |
| [16](bai-16-swift-charts.md) | Thống kê build ở tab Máy chủ (Swift Charts) |
| [17](bai-17-tim-kiem-va-chia-se.md) | Tìm kiếm, lọc job, chia sẻ log (`.searchable`, `ShareLink`, `Transferable`) |
| [18](bai-18-ipad.md) | Giao diện iPad (`NavigationSplitView`, size class) |
| [19](bai-19-animation-va-haptics.md) | Animation và haptics (`symbolEffect`, `contentTransition`, `sensoryFeedback`) |
| [20](bai-20-firebase.md) | Vận hành app với Firebase: Crashlytics, Analytics, Remote Config (🔑 dự án Firebase `ciapp-bai-hoc`) |

### Phần 3: Kỹ thuật nâng cao

| Bài | Nội dung |
| --- | --- |
| [21](bai-21-chia-module.md) | Chia module: package nội bộ `CIKit` (`CIShared`, `CIModels`, `CINetworking`, `CIFeatures`, `CIWidgetUI`), `public`/`package`/`internal`, test theo module (`swift test --package-path Packages/CIKit`) |
| [22](bai-22-snapshot-va-hieu-nang.md) | Snapshot test so với ảnh mẫu (`ImageRenderer`, bộ so ảnh và đọc PNG tự viết trong module `CISnapshot`, ngưỡng sai lệch, ảnh mẫu tạo trên CI) và performance test (`measure(metrics:)`, ngưỡng thô, không đặt baseline trên CI) |
| [23](bai-23-chay-nen-va-spotlight.md) | Chạy nền (`BGAppRefreshTask`) và tìm job bằng Spotlight (Core Spotlight) |
| [24](bai-24-ai-tren-may.md) | Tóm tắt log lỗi bằng AI trên máy (Foundation Models, `@Generable`); CI dùng bản giả vì Simulator trên máy ảo không có Apple Intelligence |
| [25](bai-25-phat-hanh.md) | Chuẩn bị phát hành: Privacy Manifest, `ITSAppUsesNonExemptEncryption`, fastlane (lane test, build_unsigned, screenshots chạy được ngay; beta, release viết sẵn), quy trình TestFlight và App Store (giải thích) |
| [26](bai-26-swift-concurrency.md) | Swift Concurrency nâng cao: log trực tiếp bằng `AsyncStream` qua `actor` dùng chung (reentrancy), `withTaskGroup` có giới hạn số task, huỷ task và debounce ô tìm trong log, đồng hồ giả trong test |
| [27](bai-27-widget-tuong-tac.md) | Widget tương tác: nút "Đã xem" (`Button(intent:)`, intent chạy trong tiến trình widget, `invalidatableContent`); control "Mở job CI" trong Trung tâm điều khiển (`ControlWidgetButton`, iOS 18, `if #available` trong `WidgetBundle`) |
| [28](bai-28-ban-dia-hoa.md) | Bản địa hoá nâng cao: số nhiều trong String Catalog (`variations`, `substitutions`, luật CLDR), định dạng theo `Locale` của View (`LocaleFormat`, test với `Locale` cố định trên Windows), bố cục phải sang trái (RTL), ngôn ngữ giả gấp đôi độ dài; script kiểm tra bản dịch hiểu variations |
| [29](bai-29-toi-uu-theo-so-do.md) | Tối ưu theo số đo: đọc JSON 5 000 job từ khoảng 1,9 giây xuống 0,14 giây (Windows, debug) nhờ tự đọc ngày giờ định dạng cố định của máy chủ; thống kê nhanh hơn 5 lần; test so với cách cũ |
| [30](bai-30-khoi-phuc-trang-thai.md) | Khôi phục trạng thái và Handoff: mỗi cửa sổ một `AppRouter`, `@SceneStorage` lưu tab, id job đang mở (JSON có phiên bản) và chữ tìm kiếm, bỏ qua an toàn bản lưu hỏng, của máy chủ khác, job đã xoá; Handoff màn chi tiết job bằng `NSUserActivity`, nhận chung đường với Spotlight và deep link; UI test dùng bản lưu giả lập |
| [31](bai-31-swift-macro.md) | Tự viết Swift macro: `#URL("…")` kiểm tra URL lúc biên dịch, trả `URL` không optional (target `.macro` với swift-syntax, lỗi biên dịch tiếng Việt kèm đề xuất sửa, test bằng `assertMacroExpansion` với Swift Testing chạy trên Windows); CI và fastlane cần `-skipMacroValidation` |
| [32](bai-32-server-sent-events.md) | Server-Sent Events: log trực tiếp, danh sách job và hàng đợi do máy chủ đẩy về (`URLSession.bytes(for:)`, bộ đọc frame theo chuẩn WHATWG tự viết, test trên Windows), nối lại bằng `Last-Event-ID` không mất và không lặp log, giãn cách khi thử lại, quay về hỏi định kỳ khi máy chủ cũ hay mạng không cho; so với polling, WebSocket, push |
| [33](bai-33-trai-nghiem-kieu-apple.md) | Trải nghiệm kiểu app Apple: bàn phím có đường thoát (`@FocusState`, nút "Xong" trên bàn phím số, Return chuyển ô, `scrollDismissesKeyboard`), vuốt dòng để chạy lại hay huỷ (`swipeActions`, dùng chung quy tắc với menu), thao tác phá huỷ ở cuối menu và hỏi lại khi có gì để mất, lỗi thao tác tách khỏi lỗi tải, trạng thái log nhất quán, thời gian tương đối tự cập nhật (`TimelineView`, bẫy `context.date`), dòng "Đang lọc" |

CI dùng chung cho mọi bài: kiểm tra đủ bản dịch tiếng Anh, bảng độ phủ code, chia 3 máy test chạy cùng lúc ([Quy trình và CI](quy-trinh-ci.md)).

## Làm tiếp

Đã làm hết các bài làm được trên Windows (Bài 1–33) và các việc nhỏ đi kèm: ảnh mẫu snapshot (Bài 22), ảnh iPad trên CI
(Bài 18), ảnh đúng cỡ App Store, `FirebaseAnalyticsCore`, [chính sách quyền riêng tư](chinh-sach-quyen-rieng-tu.md) (Bài 25).

Còn một việc người dùng tự làm, cần đăng nhập tài khoản Firebase: bật Crashlytics và tạo tham số Remote Config trên
Firebase Console (xem [Firebase](bai-20-firebase.md)).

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
| M8 | Phát hành | Chạy lane `beta`, `release` đã viết sẵn ở Bài 25 ([Chuẩn bị phát hành](bai-25-phat-hanh.md)): TestFlight, App Store Connect, StoreKit với sản phẩm thật, xét duyệt của Apple | Tài khoản trả phí |
| M9 | Mở rộng nền tảng | App Apple Watch, Mac (Catalyst hoặc SwiftUI macOS) | Mac |

Thứ tự gợi ý: M1 → M2 → M3 → M8 (phát hành sớm để học quy trình), các bài còn lại theo nhu cầu.
