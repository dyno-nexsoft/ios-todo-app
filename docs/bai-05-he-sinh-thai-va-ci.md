# Bài 5: Hệ sinh thái iOS và học không cần Mac

[← Bài 4](bai-04-mvvm-va-test.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 6 →](bai-06-khung-app-design-system.md)

Bài này nhìn toàn cảnh: một app iOS gồm những gì, công cụ nào build nó, và vì sao repo này học được trên Windows.

## App iOS gồm những gì

| Thành phần | Là gì | Trong repo |
| --- | --- | --- |
| Project Xcode | danh sách target, file, cấu hình build | sinh từ [project.yml](../project.yml) bằng **XcodeGen** |
| Target | một sản phẩm: app, widget extension, bộ test | `CIApp`, `CIAppWidget`, `CIAppTests`, `CIAppUITests` |
| Info.plist, entitlements | khai báo với iOS: quyền, tên hiển thị, App Group… | [Config/](../Config/) |
| Asset catalog | icon, màu | `CIApp/Resources/Assets.xcassets` |
| Swift Package | thư viện, kể cả package nội bộ | [Packages/CIKit](../Packages/CIKit/) ([Bài 21](bai-21-chia-module.md)), Firebase |
| Bundle ID | tên định danh app, dạng tên miền đảo ngược | [Kiến trúc: Bundle ID](kien-truc.md#bundle-id-và-các-tên-định-danh) |

Các mảng sẽ gặp ở các bài sau: thiết kế giao diện (Bài 6), đa ngôn ngữ và trợ năng (7), mạng và bảo mật (8), thông báo (9),
Face ID (10), widget (11, 27), camera (12), mua trong app (13), Live Activity (14), dữ liệu (15), biểu đồ (16), iPad (18),
Firebase (20), module (21), test nâng cao (22), chạy nền (23), AI (24), phát hành (25), concurrency (26)…

## Vì sao không cần Mac

Xcode chỉ chạy trên macOS. Repo này thay Mac bằng **GitHub Actions** (máy macOS trên mây, miễn phí cho repo public):

```
Windows: viết code ──► git push ──► GitHub Actions (macOS)
                                    ├─ XcodeGen sinh project
                                    ├─ build, chạy unit test + UI test trên iPhone Simulator
                                    ├─ chụp ảnh từng màn hình, quay video ──► ảnh hiện trong PR
                                    └─ build .ipa chưa ký ──► cài lên iPhone bằng Sideloadly
```

Trên Windows còn làm được: `swift test` cho phần logic ([Chạy unit test trên Windows](test-tren-windows.md)),
SwiftFormat và SwiftLint ([Lint và định dạng](lint-va-dinh-dang.md)). Quy trình đầy đủ: [Quy trình làm việc và CI](quy-trinh-ci.md).
Cài app lên iPhone thật: [Cài lên iPhone](cai-len-iphone.md).

| Việc | Windows | CI (macOS) | Cần Mac / tài khoản trả phí |
| --- | :---: | :---: | :---: |
| Viết code, test logic | ✓ | ✓ | |
| Build app, chạy trên Simulator, xem ảnh | | ✓ | |
| Cài lên iPhone (hết hạn sau 7 ngày) | ✓ Sideloadly | | |
| Xcode Previews, debug từng dòng, Instruments | | | Mac |
| Push thật qua APNs, TestFlight, App Store | | | tài khoản trả phí |

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [project.yml](../project.yml): target, `sources`, `dependencies`, `settings`.
2. [.github/workflows/ci.yml](../.github/workflows/ci.yml): các bước của job `test`, chạy trên 2 máy cùng lúc (`screenshots` và `flows`; máy `flows` build thêm `.ipa`).
3. [ScreenshotTests.swift](../CIAppUITests/ScreenshotTests.swift) và [UITestCase.swift](../CIAppUITests/Support/UITestCase.swift): `snapshot("NN-ten")` lưu ảnh ở đâu.
4. [.github/workflows/release.yml](../.github/workflows/release.yml): workflow ngắn nhất repo, đọc trước để quen cú pháp (`on:`, `jobs:`, `steps:`), rồi mới đọc `ci.yml`.

**Bài tập:**

1. Mở tab Actions của repo trên GitHub, chọn lượt chạy mới nhất của `iOS CI`: tìm bước nào tốn thời gian nhất, tải artifact
   video UI test về xem.
   Gợi ý: trang Summary của lượt chạy có bảng kết quả test và độ phủ code.
2. Đổi `INFOPLIST_KEY_CFBundleDisplayName` của app trong `project.yml` (tên dưới icon), push nhánh và xem CI tự commit lại
   `CIApp.xcodeproj` vào nhánh.
   Gợi ý: không bao giờ sửa project trong Xcode; `project.yml` là nguồn duy nhất.
3. Thêm một ảnh chụp mới vào `ScreenshotTests` (ví dụ màn Build sau khi cuộn xuống cuối), xem ảnh xuất hiện trong comment PR.
   Gợi ý: dùng tên số tiếp theo chưa có trong `docs/screenshots/`.
4. Cài `.ipa` của Release mới nhất lên iPhone bằng Sideloadly theo [Cài lên iPhone](cai-len-iphone.md).

**Tự kiểm tra:**

1. Vì sao repo commit `project.yml` mà không sửa project trong Xcode?
2. Việc nào làm được trên Windows, việc nào chỉ CI làm được, việc nào cần Mac thật?
3. `.ipa` chưa ký cài lên iPhone bằng cách nào, giới hạn gì?
4. Target là gì? App này có mấy target?
