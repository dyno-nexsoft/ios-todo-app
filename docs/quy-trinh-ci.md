# Quy trình làm việc và CI

[← README](../README.md)

## Ba workflow, mỗi cái chạy vào một lúc

| File | Khi nào chạy | Làm gì | Máy |
| --- | --- | --- | --- |
| `.github/workflows/lint.yml` | Mỗi PR (và khi merge vào `main`) có sửa file `.swift`, file bản dịch `.xcstrings` hoặc cấu hình lint | SwiftFormat, SwiftLint, `swift test` phần logic, đủ bản dịch tiếng Anh | Linux, khoảng 1 phút |
| `.github/workflows/ci.yml` | Mỗi PR (và khi merge vào `main`), trừ PR chỉ sửa tài liệu, cấu hình git (`.gitignore`, `.gitattributes`) hoặc cấu hình lint | Đồng bộ project, build, unit test + UI test chia cho 3 máy chạy cùng lúc, ảnh, `.ipa` | macOS, 10–20 phút |
| `.github/workflows/release.yml` | Sau khi `ci.yml` trên `main` chạy xanh | Tạo Release kèm `.ipa` | Linux, vài giây |

Lint chạy trên Linux nên báo lỗi định dạng sau khoảng 1 phút, không phải chờ máy macOS. Chạy được cả ba công cụ trên máy Windows trước khi push: xem [Lint và định dạng code](lint-va-dinh-dang.md) và [Chạy unit test trên Windows](test-tren-windows.md).

## Mỗi bài học là một Pull Request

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
                                                      │
                                                      └─ 6. ci.yml trên main xanh: release.yml tạo Release kèm .ipa
```

**Quy tắc quan trọng:** cấu hình project (target, Bundle ID, phiên bản, Info.plist…) được sửa trong **`project.yml`**, không sửa trong Xcode. Thêm hoặc xoá file `.swift` thì không cần sửa gì, CI tự cập nhật project. Nếu sửa thẳng trong Xcode, thay đổi sẽ bị ghi đè ở lần đồng bộ sau.

PR chỉ sửa tài liệu (file `.md`, thư mục `docs/`) thì không workflow nào chạy, vì không có gì cần build hay kiểm tra lại.

**Độ phủ code (coverage):** trang tóm tắt của job `Test (unit test, luồng chính, thông báo)` có bảng phần trăm dòng code được test chạy qua, theo từng thư mục, thư mục ít test nhất ở đầu (`ci/coverage-summary.py`). Bảng chỉ để biết nên viết thêm test ở đâu, không làm đỏ CI. Code giao diện chỉ được tính khi màn hình đó thật sự hiện ra trong UI test, nên con số của các thư mục `Features/` thường thấp hơn phần logic.

Sau khi merge, nhớ cập nhật code ở máy bằng `git pull`. Nếu CI vừa commit vào nhánh PR thì cũng cần `git pull` trước khi push tiếp.

## Artifact của mỗi lần chạy CI

Vào tab **Actions**, chọn một run, kéo xuống phần **Artifacts**:

UI test chạy lần lượt từng test, nên được chia cho **3 máy macOS chạy cùng lúc**, mỗi máy tự build rồi chạy một phần:

| Máy (`key`) | Chạy |
| --- | --- |
| `audit` | Kiểm tra trợ năng (`AccessibilityAuditTests`) |
| `screenshots` | Chụp ảnh giao diện (`ScreenshotTests`) |
| `flows` | Mọi test còn lại: unit test, luồng chính, deep link, thông báo, push giả lập. Test mới thêm sau này tự rơi vào máy này |

Mỗi máy có artifact riêng, đuôi là `key` của máy:

- `screenshots-…`: ảnh PNG của từng màn hình (job đăng ảnh gom ảnh của cả 3 máy)
- `ui-flow-video-…`: video quá trình UI test trên máy đó
- `TestResults-xcresult-…`: kết quả test chi tiết, chỉ có khi máy đó đỏ
- `CIApp-unsigned-ipa`: file để cài lên iPhone thật. **Chỉ lấy từ run xanh**: file .ipa được build song song với test, nên run có test đỏ vẫn có file này.

## Release

Cách dễ hơn để lấy file .ipa: mỗi lần merge vào `main` mà `ci.yml` chạy xanh, `release.yml` tự tạo một bản trong tab **Releases** của repo, kèm file `CIApp-unsigned.ipa`, đặt tên kiểu `v2.0.0-build.57` (số build cũng hiện trong app ở Cài đặt → Thông tin). Link tải bản mới nhất không bao giờ đổi:
[releases/latest/download/CIApp-unsigned.ipa](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa)
