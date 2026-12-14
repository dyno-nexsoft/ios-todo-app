# CI: app iOS theo dõi máy chủ CI, học iOS không cần Mac

App iOS viết bằng **SwiftUI** để làm việc với máy chủ CI qua REST API `/api/v1`: xem job và log trực tiếp, bắt đầu build, huỷ, chạy lại hoặc ưu tiên job, xem tình trạng máy chủ. Chưa có máy chủ thì bấm **Dùng thử với dữ liệu mẫu**.

Mọi thứ làm được từ máy Windows: **GitHub Actions (macOS runner)** build, test, chụp màn hình và xuất file `.ipa`.

**Tải bản mới nhất cho iPhone:** [CIApp-unsigned.ipa](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa) (cài bằng Sideloadly, xem [hướng dẫn](docs/cai-len-iphone.md)).

> Repo này **public**. Địa chỉ máy chủ, API key và tên máy thật **không nằm trong code**: người dùng nhập địa chỉ trong app, còn dữ liệu mẫu chỉ dùng tên chung chung.

## Tài liệu

| | |
| --- | --- |
| [Chức năng](docs/chuc-nang.md) | Các tab, API dùng, dữ liệu mẫu, cách kết nối máy chủ thật |
| [Kiến trúc](docs/kien-truc.md) | MVVM, Dependency Injection, bảo mật, cấu trúc thư mục, đa ngôn ngữ |
| [Quy trình và CI](docs/quy-trinh-ci.md) | Mỗi bài một Pull Request, `project.yml`, artifact, Release |
| [Lộ trình bài học](docs/lo-trinh-bai-hoc.md) | Các bài đã xong, đang làm, sắp làm, và các bài cần Mac hoặc tài khoản Apple trả phí |
| [Thông báo và deep link](docs/thong-bao-va-deep-link.md) | Báo khi job xong, link `ciapp://` mở thẳng màn hình, push giả lập |
| [Khoá app bằng Face ID](docs/khoa-app-face-id.md) | LocalAuthentication, `scenePhase`, che nội dung khi rời app, Face ID giả cho UI test |
| [Widget và App Intents](docs/widget-va-app-intents.md) | Widget màn hình chính, App Group, Siri và Phím tắt |
| [Widget tương tác và Trung tâm điều khiển](docs/widget-tuong-tac.md) | Nút trong widget (`Button(intent:)`, intent chạy trong tiến trình widget, `invalidatableContent`), control iOS 18 (`ControlWidgetButton`) mở app, intent có mặt ở cả app lẫn widget, vì sao không có nút "Làm mới" |
| [Quét mã QR](docs/quet-qr.md) | Điền địa chỉ máy chủ bằng camera (VisionKit) hoặc ảnh (Vision), tạo mã QR cho máy chủ |
| [Mua trong app (StoreKit 2)](docs/storekit.md) | Mục "Ủng hộ tác giả": consumable, xác minh giao dịch, file `.storekit` |
| [Live Activity](docs/live-activities.md) | Theo dõi build trên màn hình khoá và Dynamic Island (ActivityKit), push của ActivityKit |
| [Xem offline bằng SwiftData](docs/swiftdata-offline.md) | `@Model`, container, context, migration; lưu job và log theo từng máy chủ, xem khi mất mạng |
| [Biểu đồ bằng Swift Charts](docs/swift-charts.md) | Mục "Thống kê" của tab Máy chủ: `BarMark`, `RuleMark`, cột xếp chồng, VoiceOver cho từng cột, màu đủ tương phản |
| [Tìm kiếm, lọc và chia sẻ](docs/tim-kiem-va-chia-se.md) | `.searchable`, lọc không dấu, `ContentUnavailableView.search`; chia sẻ log thành file (`ShareLink`, `Transferable`), chia sẻ link job |
| [Giao diện iPad](docs/ipad.md) | Size class, `NavigationSplitView` (danh sách và chi tiết cạnh nhau), chọn job qua `AppRouter`, giới hạn độ rộng nội dung |
| [Firebase: Crashlytics, Analytics, Remote Config](docs/firebase.md) | Báo cáo crash và lỗi non-fatal, sự kiện sử dụng, cờ tính năng đổi từ xa; file cấu hình trong GitHub Secret, app vẫn chạy khi không có Firebase |
| [Animation và haptics](docs/animation-va-haptics.md) | Huy hiệu trạng thái đổi mượt (`symbolEffect`, `contentTransition`), chữ số cuộn, rung bằng `.sensoryFeedback`, tôn trọng Giảm chuyển động, UI test ổn định với animation |
| [Chạy nền và Spotlight](docs/chay-nen-va-spotlight.md) | Làm mới nền (`BGAppRefreshTask`, `.backgroundTask`): báo job xong khi app đã đóng, cập nhật widget; tìm job trên màn hình chính bằng Core Spotlight |
| [Khôi phục trạng thái và Handoff](docs/khoi-phuc-trang-thai.md) | Vòng đời scene, `@SceneStorage` so với `@AppStorage` và SwiftData, mỗi cửa sổ một router, route `Codable` có phiên bản, bỏ qua an toàn dữ liệu cũ (job đã xoá, đổi máy chủ); Handoff bằng `NSUserActivity` đi chung đường với deep link và Spotlight |
| [Tóm tắt log lỗi bằng AI trên máy](docs/ai-tren-may.md) | Foundation Models (iOS 26): `LanguageModelSession`, guided generation (`@Generable`, `@Guide`), stream, kiểm tra Apple Intelligence, context window, chạy hoàn toàn trên máy; bản giả cho CI |
| [Chuẩn bị phát hành](docs/phat-hanh.md) | Privacy Manifest (lý do dùng API, dữ liệu Firebase thu thập), nhãn App Privacy, khai báo mã hoá, fastlane (test, build, TestFlight, App Store), App Review và checklist trước khi nộp |
| [Snapshot test và performance test](docs/snapshot-va-hieu-nang.md) | So giao diện với ảnh mẫu từng pixel (`ImageRenderer`, ngưỡng sai lệch, bộ đọc PNG tự viết), quy trình tạo và cập nhật ảnh mẫu trên CI; đo đường nóng bằng `measure`, vì sao không đặt baseline trên CI |
| [Tối ưu theo số đo](docs/toi-uu-theo-so-do.md) | Đo → tìm nguyên nhân → sửa → đo lại → khoá bằng test: đọc JSON nhanh hơn 14 lần (tự đọc ngày giờ định dạng cố định, lạ thì về `ISO8601DateFormatter`), so với `ISO8601FormatStyle` và formatter dùng chung, `startOfDay` ra khỏi vòng lặp |
| [Swift Concurrency nâng cao](docs/swift-concurrency.md) | Log trực tiếp bằng `AsyncStream`, `actor` dùng chung và reentrancy, `withTaskGroup` có giới hạn số task, huỷ task và debounce ô tìm kiếm, `Sendable` trong Swift 6, test bằng đồng hồ giả (không chờ thời gian thật) |
| [Bản địa hoá nâng cao](docs/ban-dia-hoa.md) | String Catalog, số nhiều theo luật CLDR (`variations`, `substitutions`), định dạng ngày giờ, thời lượng, phần trăm theo `Locale` của View, bố cục phải sang trái (RTL), ngôn ngữ giả gấp đôi độ dài, kiểm tra bản dịch trên CI |
| [Chia module](docs/chia-module.md) | Package Swift nội bộ `CIKit` (5 module): sơ đồ phụ thuộc, `public`/`package`/`internal`, package nội bộ trong XcodeGen, test theo module, được và mất gì |
| [Tự viết Swift macro](docs/swift-macro.md) | Macro `#URL("…")` kiểm tra URL lúc biên dịch: các loại macro, cây cú pháp và swift-syntax, lỗi biên dịch tiếng Việt kèm đề xuất sửa, sandbox, test bằng `assertMacroExpansion`, cái giá (thời gian build swift-syntax, phải tin macro trong Xcode) |
| [Cài lên iPhone](docs/cai-len-iphone.md) | Sideloadly với Apple ID miễn phí |
| [Chạy unit test trên Windows](docs/test-tren-windows.md) | `swift test` cho phần logic, không cần Mac |
| [Lint và định dạng code](docs/lint-va-dinh-dang.md) | SwiftFormat, SwiftLint: chạy trên máy và trên CI |

## Giao diện mới nhất (nhánh `main`)

| Kết nối | Danh sách job | Chi tiết job lỗi | Log |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/01-ket-noi.png" width="180"> | <img src="docs/screenshots/02-danh-sach-job.png" width="180"> | <img src="docs/screenshots/03-chi-tiet-job-loi.png" width="180"> | <img src="docs/screenshots/04-log.png" width="180"> |

| Build mới | Máy chủ | Cài đặt | Dark Mode |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/05-build.png" width="180"> | <img src="docs/screenshots/06-may-chu.png" width="180"> | <img src="docs/screenshots/07-cai-dat.png" width="180"> | <img src="docs/screenshots/09-log-dang-chay-toi.png" width="180"> |

| English: Jobs | English: Job | English: Build | Chữ cỡ lớn |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/10-en-danh-sach.png" width="180"> | <img src="docs/screenshots/11-en-chi-tiet.png" width="180"> | <img src="docs/screenshots/12-en-build.png" width="180"> | <img src="docs/screenshots/14-chi-tiet-chu-lon.png" width="180"> |

*Ảnh do CI tự chụp trong mỗi Pull Request và commit vào `docs/screenshots/`, nên clone về là có, xem offline được.*
