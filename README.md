# CI: app iOS theo dõi máy chủ CI, học iOS không cần Mac

App iOS viết bằng **SwiftUI** để làm việc với máy chủ CI qua REST API `/api/v1`: xem job và log trực tiếp, bắt đầu build, huỷ, chạy lại hoặc ưu tiên job, xem tình trạng máy chủ. Chưa có máy chủ thì bấm **Dùng thử với dữ liệu mẫu**.

Mọi thứ làm được từ máy Windows: **GitHub Actions (macOS runner)** build, test, chụp màn hình và xuất file `.ipa`.

**Tải bản mới nhất cho iPhone:** [CIApp-unsigned.ipa](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa) (cài bằng Sideloadly, xem [hướng dẫn](docs/cai-len-iphone.md)).

> Repo này **public**. Địa chỉ máy chủ, API key và tên máy thật **không nằm trong code**: người dùng nhập địa chỉ trong app, còn dữ liệu mẫu chỉ dùng tên chung chung.

## Tài liệu

| | |
| --- | --- |
| [Lộ trình bài học](docs/lo-trinh-bai-hoc.md) | **Bắt đầu ở đây**: 33 bài theo thứ tự, mỗi bài có bài tập để tự học lại; các bài cần Mac hoặc tài khoản Apple trả phí |
| [Chức năng](docs/chuc-nang.md) | Các tab, API dùng, dữ liệu mẫu, cách kết nối máy chủ thật |
| [Kiến trúc](docs/kien-truc.md) | MVVM, Dependency Injection, bảo mật, cấu trúc thư mục, Bundle ID, đa ngôn ngữ |
| [Quy trình và CI](docs/quy-trinh-ci.md) | Mỗi bài một Pull Request, `project.yml`, artifact, Release |
| [Cài lên iPhone](docs/cai-len-iphone.md) | Sideloadly với Apple ID miễn phí |
| [Chạy unit test trên Windows](docs/test-tren-windows.md) | `swift test` cho phần logic, không cần Mac |
| [Lint và định dạng code](docs/lint-va-dinh-dang.md) | SwiftFormat, SwiftLint: chạy trên máy và trên CI |
| [Chính sách quyền riêng tư](docs/chinh-sach-quyen-rieng-tu.md) | Dữ liệu app lưu, gửi đi đâu; báo cáo lỗi ẩn danh chỉ khi người dùng bật (tiếng Việt, English) |

### Các bài học

**Nền tảng (app Todo, rồi app CI):** [1. Swift cơ bản](docs/bai-01-swift-co-ban.md) · [2. SwiftUI cơ bản](docs/bai-02-swiftui-co-ban.md) · [3. Lưu dữ liệu (SwiftData, UserDefaults, Keychain)](docs/bai-03-luu-du-lieu.md) · [4. MVVM và viết test](docs/bai-04-mvvm-va-test.md) · [5. Hệ sinh thái iOS và học không cần Mac](docs/bai-05-he-sinh-thai-va-ci.md) · [6. Khung app: Design System, TabView, Dark Mode](docs/bai-06-khung-app-design-system.md) · [7. Đa ngôn ngữ và trợ năng](docs/bai-07-da-ngon-ngu-va-tro-nang.md) · [8. App iOS cho máy chủ CI (REST API, MVVM, Keychain)](docs/bai-08-app-ci-rest-api.md)

**Tính năng của hệ thống iOS:** [9. Thông báo và deep link](docs/bai-09-thong-bao-va-deep-link.md) · [10. Khoá app bằng Face ID](docs/bai-10-khoa-app-face-id.md) · [11. Widget và App Intents](docs/bai-11-widget-va-app-intents.md) · [12. Quét mã QR để kết nối máy chủ](docs/bai-12-quet-qr.md) · [13. Mua trong app với StoreKit 2: "Ủng hộ tác giả"](docs/bai-13-storekit.md) · [14. Live Activity theo dõi build](docs/bai-14-live-activities.md) · [15. Xem offline bằng SwiftData](docs/bai-15-swiftdata-offline.md) · [16. Biểu đồ thống kê bằng Swift Charts](docs/bai-16-swift-charts.md) · [17. Tìm kiếm, lọc job và chia sẻ log](docs/bai-17-tim-kiem-va-chia-se.md) · [18. Giao diện iPad với NavigationSplitView](docs/bai-18-ipad.md) · [19. Animation và haptics](docs/bai-19-animation-va-haptics.md) · [20. Vận hành app với Firebase (Crashlytics, Analytics, Remote Config)](docs/bai-20-firebase.md)

**Kỹ thuật nâng cao:** [21. Chia code thành module](docs/bai-21-chia-module.md) · [22. Snapshot test và performance test](docs/bai-22-snapshot-va-hieu-nang.md) · [23. Chạy nền và tìm job bằng Spotlight](docs/bai-23-chay-nen-va-spotlight.md) · [24. Tóm tắt log lỗi bằng AI trên máy](docs/bai-24-ai-tren-may.md) · [25. Chuẩn bị phát hành: Privacy Manifest, fastlane, TestFlight và App Store](docs/bai-25-phat-hanh.md) · [26. Swift Concurrency nâng cao](docs/bai-26-swift-concurrency.md) · [27. Widget tương tác và nút trong Trung tâm điều khiển](docs/bai-27-widget-tuong-tac.md) · [28. Bản địa hoá nâng cao](docs/bai-28-ban-dia-hoa.md) · [29. Tối ưu theo số đo](docs/bai-29-toi-uu-theo-so-do.md) · [30. Khôi phục trạng thái và Handoff](docs/bai-30-khoi-phuc-trang-thai.md) · [31. Tự viết Swift macro](docs/bai-31-swift-macro.md) · [32. Server-Sent Events (SSE)](docs/bai-32-server-sent-events.md) · [33. Trải nghiệm kiểu app Apple: nhập liệu, thao tác nhanh, phản hồi](docs/bai-33-trai-nghiem-kieu-apple.md)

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

| iPad (danh sách và chi tiết cạnh nhau) |
| :---: |
| <img src="docs/screenshots/30-ipad-job.png" width="560"> |

*Ảnh do CI tự chụp trong mỗi Pull Request và commit vào `docs/screenshots/`, nên clone về là có, xem offline được.*
