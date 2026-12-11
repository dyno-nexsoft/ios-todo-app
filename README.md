# TodoApp: học iOS không cần Mac

App Todo viết bằng **SwiftUI + SwiftData**. Repo chứa sẵn project Xcode hoàn chỉnh (`TodoApp.xcodeproj`). **GitHub Actions (macOS runner)** lo việc build, test, chụp màn hình và xuất file `.ipa` để cài lên iPhone thật, nên mọi thứ đều làm được từ máy Windows.

## Giao diện mới nhất (nhánh `main`)

| Danh sách rỗng | Thêm việc | Có dữ liệu | Lọc "Đã xong" |
| :---: | :---: | :---: | :---: |
| <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/01-danh-sach-rong.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/02-sheet-them-viec.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/03-danh-sach-co-du-lieu.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/04-loc-da-xong.png" width="180"> |

| Thống kê | Cài đặt | Dark Mode | Chữ cỡ lớn |
| :---: | :---: | :---: | :---: |
| <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/05-thong-ke.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/06-cai-dat.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/07-danh-sach-toi.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/09-chu-lon.png" width="180"> |

| English: To-dos | English: Statistics | English: Settings |
| :---: | :---: | :---: |
| <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/10-en-danh-sach.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/11-en-thong-ke.png" width="180"> | <img src="https://raw.githubusercontent.com/dyno-nexsoft/ios-todo-app/ci-screenshots/main/12-en-cai-dat.png" width="180"> |

*Ảnh do CI tự chụp mỗi lần `main` thay đổi.*

## Đa ngôn ngữ

Ngôn ngữ gốc là **tiếng Việt** (chuỗi viết thẳng trong code). Bản dịch nằm trong `TodoApp/Resources/Localizable.xcstrings`. Thêm một chuỗi mới vào giao diện thì phải thêm bản dịch tiếng Anh vào file này. Trên iPhone, đổi ngôn ngữ riêng cho app ở **Cài đặt → Todo → Ngôn ngữ**.

## Cấu trúc

```
TodoApp.xcodeproj            ← project Xcode hoàn chỉnh (Mac: mở là chạy)
project.yml                  ← cấu hình project dạng văn bản (XcodeGen), sửa được trên Windows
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

## Luồng làm việc: mỗi bài học là một Pull Request

```
nhánh bai-6-...  ──push──►  Pull Request vào main
                              │
                              ├─ 1. Đồng bộ project: sinh TodoApp.xcodeproj từ project.yml,
                              │     nếu khác bản đã commit thì CI tự commit vào nhánh PR
                              ├─ 2. Test: unit test + UI test trên iPhone Simulator, quay video
                              ├─ 3. Build .ipa chưa ký
                              └─ 4. Comment ảnh giao diện vào PR
                              │
                       Xem ảnh, duyệt ──► Merge ──► main có project mới + ảnh README cập nhật
```

**Quy tắc quan trọng:** cấu hình project (target, Bundle ID, phiên bản, Info.plist…) được sửa trong **`project.yml`**, không sửa trong Xcode. Thêm hoặc xoá file `.swift` thì không cần sửa gì, CI tự cập nhật project. Nếu sửa thẳng trong Xcode, thay đổi sẽ bị ghi đè ở lần đồng bộ sau.

> Khi nào có Mac và muốn bỏ XcodeGen: xoá `project.yml` và job `xcodeproj` trong CI. Từ lúc đó `TodoApp.xcodeproj` là project Xcode bình thường, sửa trực tiếp trong Xcode.

Sau khi merge, nhớ cập nhật code ở máy bằng `git pull`. Nếu CI vừa commit vào nhánh PR thì cũng cần `git pull` trước khi push tiếp.

## Artifact của mỗi lần chạy CI

Vào tab **Actions**, chọn một run, kéo xuống phần **Artifacts**:

- `screenshots`: ảnh PNG của từng màn hình
- `ui-flow-video`: video toàn bộ quá trình UI test
- `TodoApp-unsigned-ipa`: file để cài lên iPhone thật

## Cài lên iPhone thật (Apple ID miễn phí, trên Windows)

1. Cài **iTunes** và **iCloud** bản tải từ website Apple (không dùng bản Microsoft Store).
2. Cài **Sideloadly** (sideloadly.io).
3. Cắm iPhone vào máy tính bằng cáp, bấm **Tin cậy** trên iPhone.
4. Tải artifact `TodoApp-unsigned-ipa`, giải nén ra `TodoApp-unsigned.ipa`, rồi kéo file vào Sideloadly.
5. Nhập Apple ID và bấm **Start**. Nên dùng một Apple ID phụ.
6. Trên iPhone:
   - Vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, bật lên rồi khởi động lại máy.
   - Vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị**, chọn Apple ID của bạn rồi bấm **Tin cậy**.

Giới hạn khi dùng Apple ID miễn phí: app **hết hạn sau 7 ngày** (cài lại bằng Sideloadly là được), và mỗi lúc chỉ cài được tối đa 3 app. Cài bản mới đè lên bản cũ (cùng Bundle ID) thì dữ liệu trong app vẫn còn.
