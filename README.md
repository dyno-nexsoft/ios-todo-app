# CI: app iOS theo dõi máy chủ CI, học iOS không cần Mac

App iOS viết bằng **SwiftUI** để làm việc với máy chủ CI nội bộ (REST API `/api/v1`): xem danh sách job, xem chi tiết và log chạy trực tiếp, bắt đầu build mới, huỷ, chạy lại hoặc ưu tiên job, và xem tình trạng máy chủ.

Repo chứa sẵn project Xcode hoàn chỉnh (`CIApp.xcodeproj`). **GitHub Actions (macOS runner)** lo việc build, test, chụp màn hình và xuất file `.ipa` để cài lên iPhone thật, nên mọi thứ đều làm được từ máy Windows.

> Repo này **public**. Địa chỉ máy chủ, API key và tên máy thật **không nằm trong code**: người dùng nhập địa chỉ trong app, còn dữ liệu mẫu chỉ dùng tên chung chung.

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

## Chức năng

| Tab | Làm được gì | API dùng | Cần API key |
| --- | --- | --- | :---: |
| **Job** | Danh sách mới nhất, lọc theo trạng thái, kéo để làm mới, cuộn để tải thêm, tự cập nhật mỗi 5 giây | `GET /jobs` | |
| | Chi tiết: trạng thái, nguyên nhân lỗi, máy chạy, thời gian, tham số, lệnh | `GET /jobs/{id}` | |
| | Log chạy trực tiếp, tự cuộn, chia sẻ | `GET /jobs/{id}/log?offset=` | |
| | Huỷ, chạy lại, chạy ngay (bỏ qua hàng đợi) | `POST /jobs/{id}/cancel`, `retry`, `promote` | ✓ |
| **Build** | Form build **dựng tự động từ tài liệu OpenAPI** của máy chủ | `GET /openapi.json`, `POST /jobs/build` | ✓ |
| **Máy chủ** | Job đang chạy, hàng đợi, các dịch vụ, phiên bản, thời gian chạy liên tục | `GET /status`, `GET /health` | |
| **Cài đặt** | Đổi máy chủ, API key (lưu trong Keychain), chế độ màu, ngôn ngữ | | |

Chưa có máy chủ? Bấm **Dùng thử với dữ liệu mẫu**: app dùng máy chủ giả lập chạy ngay trong app. Dữ liệu mẫu là CI kiểu Xcode Cloud cho một app giả tên "Notes": build, test, phân tích, archive cho iPhone, iPad, Mac, Apple Watch, Apple TV, Apple Vision Pro rồi gửi lên TestFlight.

### Kết nối máy chủ thật

1. iPhone phải vào **cùng mạng Wi-Fi** với máy chủ. Lần đầu, iOS hỏi quyền **Mạng cục bộ**: chọn **Cho phép**.
2. Nhập địa chỉ, ví dụ `ten-may.local` hoặc dán nguyên link tài liệu `https://ten-may.local/api/v1/docs`. Không ghi `http://` thì app dùng HTTPS.
3. Máy chủ dùng **chứng chỉ tự ký** thì app hỏi có tin cậy không, kèm dấu vân tay SHA-256. Chỉ bấm tin cậy khi dấu vân tay khớp với máy chủ. Xem dấu vân tay trên máy tính bằng lệnh:
   ```
   openssl s_client -connect ten-may.local:443 </dev/null 2>/dev/null | openssl x509 -noout -fingerprint -sha256
   ```
4. Xem job và log không cần API key. Muốn build, huỷ hay chạy lại thì nhập API key trong **Cài đặt**.

## Kiến trúc

```
View (SwiftUI)  ──►  ViewModel (@Observable)  ──►  any CIAPI (protocol)
                                                     ├─ HTTPCIClient   máy chủ thật (URLSession + async/await)
                                                     └─ DemoCIServer   máy chủ giả lập (actor), dùng cho demo, UI test, Preview
```

- **MVVM**: View chỉ hiển thị; dữ liệu và logic tải trang, gộp trang, polling log nằm trong ViewModel.
- **Dependency Injection**: ViewModel nhận `any CIAPI` qua `init`. Unit test truyền máy chủ giả vào, không cần mạng.
- **Bảo mật**: API key nằm trong **Keychain**, gửi qua header `X-API-Key`, không bao giờ nằm trong URL. Chứng chỉ tự ký chỉ được chấp nhận khi dấu vân tay khớp với cái người dùng đã đồng ý (TOFU, giống SSH).

```
CIApp.xcodeproj              ← project Xcode hoàn chỉnh (Mac: mở là chạy)
project.yml                  ← cấu hình project dạng văn bản (XcodeGen), sửa được trên Windows
Config/CIApp-Info.plist      ← App Transport Security (cho phép gọi máy trong mạng nội bộ)
CIApp/
  App/                       ← CIApp (điểm khởi động), RootView (tab), ServerStore (kết nối, API key),
                               AppConfig (tên Keychain, URL, thời gian làm mới…)
  Shared/                    ← dùng chung với UI test: LaunchArgument, AccessibilityID, AppTab
  Networking/                ← CIAPI, HTTPCIClient, TrustDelegate, KeychainStore, JSONValue, CIDate…
  Models/                    ← Job, ServerInfo, LogBuffer, JobList, BuildForm
  Demo/DemoCIServer.swift    ← máy chủ giả lập và dữ liệu mẫu
  Features/                  ← Onboarding, Jobs, JobDetail (+ Log), Build, Status, Settings
  DesignSystem/              ← token màu/khoảng cách, StatCard, SectionHeader, CardStyle
  Resources/                 ← Assets, Localizable.xcstrings (vi + en)
CIAppTests/                  ← unit test (Swift Testing), có máy chủ giả bằng URLProtocol
CIAppUITests/                ← UI test luồng chính, chụp màn hình, kiểm tra trợ năng
.github/workflows/ios.yml    ← CI
```

## Đa ngôn ngữ

Ngôn ngữ gốc là **tiếng Việt** (chuỗi viết thẳng trong code). Bản dịch nằm trong `CIApp/Resources/Localizable.xcstrings`. Thêm một chuỗi mới vào giao diện thì phải thêm bản dịch tiếng Anh vào file này. Dữ liệu từ máy chủ (tên action, log, mô tả tham số) hiển thị nguyên văn bằng `Text(verbatim:)`. Trên iPhone, đổi ngôn ngữ riêng cho app ở **Cài đặt → CI → Ngôn ngữ**.

## Luồng làm việc: mỗi bài học là một Pull Request

```
nhánh bai-8-...  ──push──►  Pull Request vào main
                              │
                              ├─ 1. Đồng bộ project: sinh CIApp.xcodeproj từ project.yml,
                              │     nếu khác bản đã commit thì CI tự commit vào nhánh PR
                              ├─ 2. Test: unit test + UI test trên iPhone Simulator, quay video
                              ├─ 3. Build .ipa chưa ký (chạy cùng lúc với bước 2, trên máy khác)
                              ├─ 4. Comment ảnh giao diện vào PR
                              └─ 5. Commit ảnh vào docs/screenshots/ của nhánh PR (nếu ảnh đổi)
                              │
                       Xem ảnh, duyệt ──► Merge ──► main có project mới + ảnh mới trong source
```

**Quy tắc quan trọng:** cấu hình project (target, Bundle ID, phiên bản, Info.plist…) được sửa trong **`project.yml`**, không sửa trong Xcode. Thêm hoặc xoá file `.swift` thì không cần sửa gì, CI tự cập nhật project. Nếu sửa thẳng trong Xcode, thay đổi sẽ bị ghi đè ở lần đồng bộ sau.

PR chỉ sửa tài liệu (file `.md`, thư mục `docs/`) thì CI không chạy, vì không có gì cần build lại.

Sau khi merge, nhớ cập nhật code ở máy bằng `git pull`. Nếu CI vừa commit vào nhánh PR thì cũng cần `git pull` trước khi push tiếp.

## Artifact của mỗi lần chạy CI

Vào tab **Actions**, chọn một run, kéo xuống phần **Artifacts**:

- `screenshots`: ảnh PNG của từng màn hình
- `ui-flow-video`: video toàn bộ quá trình UI test
- `CIApp-unsigned-ipa`: file để cài lên iPhone thật. **Chỉ lấy từ run xanh**: file .ipa được build song song với test, nên run có test đỏ vẫn có file này.

Cách dễ hơn để lấy file .ipa: mỗi lần merge vào `main` mà test xanh, CI tự tạo một bản trong tab **Releases** của repo, kèm file `CIApp-unsigned.ipa`. Link tải bản mới nhất luôn là:
https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa

## Cài lên iPhone thật (Apple ID miễn phí, trên Windows)

1. Cài **iTunes** và **iCloud** bản tải từ website Apple (không dùng bản Microsoft Store).
2. Cài **Sideloadly** (sideloadly.io).
3. Cắm iPhone vào máy tính bằng cáp, bấm **Tin cậy** trên iPhone.
4. Tải `CIApp-unsigned.ipa` ở tab **Releases** (bản mới nhất, xem link ở mục trên), rồi kéo file vào Sideloadly. Không cần giải nén.
5. Nhập Apple ID và bấm **Start**. Nên dùng một Apple ID phụ.
6. Trên iPhone:
   - Vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, bật lên rồi khởi động lại máy.
   - Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, chọn Apple ID của bạn rồi bấm **Tin cậy**.

Giới hạn khi dùng Apple ID miễn phí: app **hết hạn sau 7 ngày** (cài lại bằng Sideloadly là được), và mỗi lúc chỉ cài được tối đa 3 app. Bundle ID mới (`io.github.dynonexsoft.ciapp`) nên app CI được cài thành một app riêng, không đè lên app Todo cũ.
