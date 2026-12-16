# Quy trình làm việc và CI

[← README](../README.md)

## Ba workflow, mỗi cái chạy vào một lúc

| File | Khi nào chạy | Làm gì | Máy |
| --- | --- | --- | --- |
| `.github/workflows/lint.yml` | Mỗi PR (và khi merge vào `main`) có sửa file `.swift`, file bản dịch `.xcstrings` hoặc cấu hình lint | SwiftFormat, SwiftLint, `swift test` phần logic, đủ bản dịch tiếng Anh | Linux, khoảng 1 phút |
| `.github/workflows/ci.yml` | Mỗi PR (và khi merge vào `main`), trừ PR chỉ sửa tài liệu, cấu hình git (`.gitignore`, `.gitattributes`) hoặc cấu hình lint | Đồng bộ project, build, unit test + UI test chia cho 2 máy chạy cùng lúc, ảnh, `.ipa` | macOS, khoảng 60–75 phút (máy `flows` lâu nhất: build khoảng 10 phút, test 23–29 phút, build `.ipa` 22–25 phút) |
| `.github/workflows/release.yml` | Sau khi `ci.yml` trên `main` chạy xanh | Tạo Release kèm `.ipa` | Linux, vài giây |

Lint chạy trên Linux nên báo lỗi định dạng sau khoảng 1 phút, không phải chờ máy macOS. Chạy được cả ba công cụ trên máy Windows trước khi push: xem [Lint và định dạng code](lint-va-dinh-dang.md) và [Chạy unit test trên Windows](test-tren-windows.md).

## Mỗi bài học là một Pull Request

```
nhánh bai-8-...  ──push──►  Pull Request vào main
                              │
                              ├─ 1. Test trên 2 máy macOS: unit test + UI test trên Simulator, quay video,
                              │     kiểm tra trợ năng, build .ipa chưa ký. Nếu CIApp.xcodeproj sinh từ
                              │     project.yml khác bản đã commit thì CI tự commit vào nhánh PR
                              ├─ 2. Comment ảnh giao diện vào PR
                              └─ 3. Commit ảnh vào docs/screenshots/ của nhánh PR (nếu ảnh đổi)
                              │
                       Xem ảnh, duyệt ──► Merge ──► main có project mới + ảnh mới trong source
                                                      │
                                                      └─ 4. ci.yml trên main xanh: release.yml tạo Release kèm .ipa
```

Mỗi máy macOS tự sinh `CIApp.xcodeproj` từ `project.yml` trước khi build (`.github/actions/xcodegen`), nên hai
máy bắt đầu ngay, không chờ nhau. Trước đây mỗi lần chạy cần 5 máy macOS: một job "Đồng bộ CIApp.xcodeproj" mà
mọi job khác phải chờ, 3 máy test, 1 máy build `.ipa`. Tháng 12/2026 GitHub thiếu máy macOS ("job was not
acquired by Runner … capacity constraints"): job đồng bộ không có máy là cả lần chạy bị bỏ, không test nào
chạy. Nhiều máy hơn không làm CI tốt hơn, chỉ thêm chỗ để kẹt.

### Commit của bot (`chore(ci): …`)

Ở bước 1 và 3, CI tự commit vào nhánh PR với tên `github-actions[bot]`. `lint.yml` cũng vậy khi code chưa định dạng:
bot chạy `swiftformat .` rồi commit `chore(ci): định dạng code bằng SwiftFormat` (xem
[Lint và định dạng code](lint-va-dinh-dang.md#trên-ci)). Vì vậy trước khi đẩy tiếp, chạy `git pull --no-rebase` để lấy
các commit đó về, không thì `git push` bị từ chối. Hai workflow cùng đẩy vào một nhánh nên mỗi bước commit đều thử lại
tối đa 3 lần (lấy commit mới về bằng `git pull --rebase` rồi đẩy lại); các commit này sửa những file khác nhau nên không
xung đột.

Commit của bot vẫn tạo lượt CI mới cho PR. Repo public đặt GitHub Actions "duyệt trước khi chạy cho người đóng góp lần
đầu", và `github-actions[bot]` bị tính là người đóng góp lần đầu, nên lượt đó nằm ở trạng thái **action required**
(chờ duyệt): nhìn PR tưởng CI không chạy. Không cần duyệt: project và ảnh trong commit đó vừa được build, test, chụp
bởi chính lượt CI xanh ngay trước; code bot định dạng thì được SwiftLint kiểm tra ngay trong lượt đó và build đầy đủ
khi merge vào `main`. Để GitHub khỏi tạo lượt chờ duyệt, tin nhắn commit của bot kết thúc bằng hai dòng
trống rồi dòng `skip-checks: true` (cách bỏ qua CI của GitHub, xem "Skipping workflow runs" trong tài liệu GitHub
Actions). Vì vậy kết quả CI cần xem là lượt của commit **trước** commit bot, tức commit bạn push.

Dòng bỏ qua CI này không được lọt vào `main`, nếu không `main` bỏ qua cả `ci.yml` lẫn `release.yml`. Repo đặt
**Squash and merge** lấy tiêu đề PR làm tiêu đề commit và mô tả PR làm nội dung (Settings → General → Pull Requests →
"Default commit message" = "Pull request title and description"), không gộp tin nhắn của từng commit trong PR. Vì
thế mô tả PR cũng không được chứa dấu bỏ qua CI nào.

**Quy tắc quan trọng:** cấu hình project (target, Bundle ID, phiên bản, Info.plist…) được sửa trong **`project.yml`**, không sửa trong Xcode. Thêm hoặc xoá file `.swift` thì không cần sửa gì, CI tự cập nhật project. Nếu sửa thẳng trong Xcode, thay đổi sẽ bị ghi đè ở lần đồng bộ sau.

PR chỉ sửa tài liệu (file `.md`, thư mục `docs/`) thì không workflow nào chạy, vì không có gì cần build hay kiểm tra lại.

**Độ phủ code (coverage):** trang tóm tắt của job `Test (unit test, luồng chính, thông báo)` có bảng phần trăm dòng code được test chạy qua, theo từng thư mục, thư mục ít test nhất ở đầu (`ci/coverage-summary.py`). Bảng chỉ để biết nên viết thêm test ở đâu, không làm đỏ CI. Code giao diện chỉ được tính khi màn hình đó thật sự hiện ra trong UI test, nên con số của các thư mục `Features/` thường thấp hơn phần logic.

Sau khi merge, nhớ cập nhật code ở máy bằng `git pull`. Nếu CI vừa commit vào nhánh PR thì cũng cần `git pull` trước khi push tiếp.

## Artifact của mỗi lần chạy CI

Vào tab **Actions**, chọn một run, kéo xuống phần **Artifacts**:

UI test chạy lần lượt từng test, nên được chia cho **2 máy macOS chạy cùng lúc**, mỗi máy tự build rồi chạy một phần:

| Máy (`key`) | Chạy |
| --- | --- |
| `screenshots` | Chụp ảnh giao diện (`ScreenshotTests`) trên iPhone 17, ảnh iPad, rồi kiểm tra trợ năng (`AccessibilityAuditTests`) trên iPhone mặc định của máy CI (iPhone 16e). Audit trên iPhone 17 của CI không chạy xong kịp ("Audit failed to complete in time") |
| `flows` | So `CIApp.xcodeproj` với `project.yml`, rồi mọi test còn lại: unit test, luồng chính, deep link, thông báo, push giả lập. Test mới thêm sau này tự rơi vào máy này. Cuối cùng build `.ipa` |

Mỗi máy có artifact riêng, đuôi là `key` của máy:

- `screenshots-…`: ảnh PNG của từng màn hình (job đăng ảnh gom ảnh của cả 2 máy)
- `ui-flow-video-…`: video quá trình UI test trên máy đó
- `TestResults-xcresult-…`: kết quả test chi tiết (kể cả `TestResults-ipad.xcresult` của ảnh iPad và `TestResults-audit.xcresult` của kiểm tra trợ năng), chỉ có khi máy đó đỏ
- `simulator-notifications-log`: log thông báo của Simulator, để xem vì sao test thông báo đỏ
- `CIApp-unsigned-ipa`: file để cài lên iPhone thật. **Chỉ lấy từ run xanh**: máy `flows` build file .ipa cả khi test đỏ.

## Khi CI chạy quá lâu (bị treo)

CI có ba lớp giới hạn thời gian, để một chỗ kẹt không giữ máy macOS tới vài giờ và log chỉ ra đúng chỗ kẹt:

| Lớp | Đặt ở đâu | Mức | Quá mức thì |
| --- | --- | --- | --- |
| Từng test | `TEST_TIME_ALLOWANCE` trong `env:` của `ci.yml`, truyền cho `xcodebuild` bằng `-test-timeouts-enabled YES -default-test-execution-time-allowance` | 5 phút (test lâu nhất khoảng 2 phút) | Test đó đỏ với lỗi "exceeded execution time allowance", các test sau vẫn chạy |
| Từng bước | `timeout-minutes` của bước: bật Simulator, build, chạy test, ảnh iPad, kiểm tra trợ năng, build `.ipa` | Khoảng gấp đôi lần lâu nhất đã gặp | Bước đó đỏ; các bước sau có `if: always()` hoặc `if: success() \|\| failure()` (ảnh iPad, kiểm tra trợ năng, upload ảnh, video, kết quả test) vẫn chạy |
| Cả job | `timeout-minutes` của job `test` | 120 phút | GitHub huỷ job, chỉ còn chữ "cancelled" |

Muốn biết nên đặt mức bao nhiêu, xem thời gian thật của từng bước ở lượt chạy gần đây (đổi `RUN_ID`):

```bash
gh api repos/{owner}/{repo}/actions/runs/RUN_ID/jobs \
  --jq '.jobs[] | "== \(.name)", (.steps[] | select(.completed_at != null)
        | "\(.name)\t\((.completed_at|fromdateiso8601) - (.started_at|fromdateiso8601))s")'
```

Thời gian từng test nằm trong log của bước "Chạy test", dạng `✔ testListAndDetailSideBySide (122.463 seconds)`.

## Release

Cách dễ hơn để lấy file .ipa: mỗi lần merge vào `main` mà `ci.yml` chạy xanh, `release.yml` tự tạo một bản trong tab **Releases** của repo, kèm file `CIApp-unsigned.ipa`, đặt tên kiểu `v2.0.0-build.57` (số build cũng hiện trong app ở Cài đặt → Thông tin). Link tải bản mới nhất không bao giờ đổi:
[releases/latest/download/CIApp-unsigned.ipa](https://github.com/dyno-nexsoft/ios-todo-app/releases/latest/download/CIApp-unsigned.ipa)
