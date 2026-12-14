# Quy trình làm việc và CI

[← README](../README.md)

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
                                                      └─ 6. Test và .ipa xanh: tạo Release kèm .ipa
```

**Quy tắc quan trọng:** cấu hình project (target, Bundle ID, phiên bản, Info.plist…) được sửa trong **`project.yml`**, không sửa trong Xcode. Thêm hoặc xoá file `.swift` thì không cần sửa gì, CI tự cập nhật project. Nếu sửa thẳng trong Xcode, thay đổi sẽ bị ghi đè ở lần đồng bộ sau.

PR chỉ sửa tài liệu (file `.md`, thư mục `docs/`) thì CI không chạy, vì không có gì cần build lại.

Sau khi merge, nhớ cập nhật code ở máy bằng `git pull`. Nếu CI vừa commit vào nhánh PR thì cũng cần `git pull` trước khi push tiếp.

## Artifact của mỗi lần chạy CI

Vào tab **Actions**, chọn một run, kéo xuống phần **Artifacts**:

- `screenshots`: ảnh PNG của từng màn hình
- `ui-flow-video`: video toàn bộ quá trình UI test
- `CIApp-unsigned-ipa`: file để cài lên iPhone thật. **Chỉ lấy từ run xanh**: file .ipa được build song song với test, nên run có test đỏ vẫn có file này.

## Release

Cách dễ hơn để lấy file .ipa: mỗi lần merge vào `main` mà test xanh, CI tự tạo một bản trong tab **Releases** của repo, kèm file `CIApp-unsigned.ipa`, đặt tên kiểu `v2.0.0-build.57` (số build cũng hiện trong app ở Cài đặt → Thông tin). Link tải bản mới nhất không bao giờ đổi:
[releases/latest/download/CIApp-unsigned.ipa](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa)
