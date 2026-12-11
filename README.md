# TodoApp: học iOS không cần Mac

App Todo viết bằng **SwiftUI + SwiftData**, dùng **GitHub Actions (macOS runner)** để build, chạy test, chụp màn hình và xuất file `.ipa` cài lên iPhone thật. Mọi thứ đều làm được từ máy Windows.

## Cấu trúc

```
project.yml                  ← cấu hình XcodeGen (CI sinh ra TodoApp.xcodeproj từ file này)
TodoApp/
  App/TodoApp.swift          ← điểm khởi động app, tạo ModelContainer
  Models/                    ← TodoItem (@Model), TodoFilter, TodoValidator
  Features/TodoList/         ← TodoListView, TodoRow, AddTodoView
  Resources/Assets.xcassets  ← icon, màu chủ đạo
TodoAppTests/                ← unit test (Swift Testing)
TodoAppUITests/
  Support/UITestCase.swift   ← helper: launchApp, addTodo, snapshot
  TodoAppUITests.swift       ← kiểm tra hành vi
  ScreenshotTests.swift      ← đi qua các màn hình và chụp lại
.github/workflows/ios.yml    ← CI
```

## CI làm gì mỗi lần push hoặc mở Pull Request

1. **test**: sinh project, bật iPhone Simulator, quay video màn hình, chạy unit test và UI test.
   - Artifact `screenshots`: ảnh PNG từng màn hình.
   - Artifact `ui-flow-video`: video toàn bộ quá trình UI test.
   - Trang *Summary* của run: số test đạt hoặc lỗi, danh sách ảnh.
2. **build-ipa** (chỉ chạy khi test xanh): build bản Release cho iPhone, **chưa ký**.
   - Artifact `TodoApp-unsigned-ipa`.

Xem kết quả: tab **Actions** của repo, chọn run mới nhất, kéo xuống phần **Artifacts**.

## Cài lên iPhone thật (Apple ID miễn phí, trên Windows)

1. Cài **iTunes** và **iCloud** bản tải từ website Apple (không dùng bản Microsoft Store).
2. Cài **Sideloadly** (sideloadly.io).
3. Cắm iPhone vào máy tính bằng cáp, bấm **Tin cậy** trên iPhone.
4. Tải artifact `TodoApp-unsigned-ipa`, giải nén ra `TodoApp-unsigned.ipa`, rồi kéo file vào Sideloadly.
5. Nhập Apple ID và bấm **Start**. Nên dùng một Apple ID phụ.
6. Trên iPhone:
   - Vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, bật lên rồi khởi động lại máy.
   - Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, chọn Apple ID của bạn rồi bấm **Tin cậy**.

Giới hạn khi dùng Apple ID miễn phí: app **hết hạn sau 7 ngày** (cài lại bằng Sideloadly là được), và mỗi lúc chỉ cài được tối đa 3 app.

## Chạy trên Mac (nếu có)

```bash
brew install xcodegen
xcodegen generate
open TodoApp.xcodeproj
```
