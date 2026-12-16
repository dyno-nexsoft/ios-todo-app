# Lint và định dạng code

[← README](../README.md)

Hai công cụ giữ code gọn và đồng nhất:

| Công cụ | Làm gì | Cấu hình | Phiên bản |
| --- | --- | --- | --- |
| **SwiftFormat** | Tự sửa cách trình bày: thụt lề, khoảng trắng, thứ tự `import`… | `.swiftformat` | 0.64.8 |
| **SwiftLint** | Báo code dễ gây lỗi hoặc khó đọc: hàm quá dài, tên quá ngắn… | `.swiftlint.yml` | 0.65.1 |

Mỗi quy tắc bị tắt hay nới lỏng đều có comment giải thích ngay trong file cấu hình.

## Trên CI

Workflow `lint.yml` chạy trên Linux ở mỗi PR có sửa file `.swift`, khoảng 1 phút:

- **SwiftFormat** kiểm tra bằng `--lint`. Trên PR, code chưa định dạng thì bot tự chạy `swiftformat .` rồi commit
  `chore(ci): định dạng code bằng SwiftFormat` vào nhánh PR (job vẫn xanh, kèm cảnh báo nhắc `git pull --no-rebase`).
  Trên `main` và PR từ fork (token không được push vào nhánh của fork) thì chỉ kiểm tra: chưa định dạng là đỏ.
  Code bot vừa định dạng chưa được build lại trên PR: nó được build đầy đủ khi merge vào `main`, và `release.yml` chỉ
  phát hành bản của lượt CI xanh. Vẫn nên tự chạy `swiftformat .` trước khi push để bot ít phải ra tay.
- **SwiftLint** chạy `--strict` trên code **đã định dạng** (chờ job SwiftFormat xong): nhiều quy tắc của SwiftLint
  trùng với định dạng (khoảng trắng, dấu phẩy, dòng trống), kiểm tra bản chưa định dạng thì đỏ oan đúng những chỗ bot
  vừa sửa. Cảnh báo cũng làm đỏ, nên không có cảnh báo nào bị bỏ quên. SwiftLint chỉ tự sửa được một phần nên bot không
  sửa: lỗi SwiftLint vẫn phải sửa tay.
- **`swift test`** cho phần logic, giống [lệnh chạy trên Windows](test-tren-windows.md).
- **Bản dịch tiếng Anh**: `ci/check-translations.py` đọc `Localizable.xcstrings` và báo chuỗi chưa có bản tiếng Anh, chưa dịch xong, hoặc bản dịch thiếu/thừa chỗ điền giá trị (`%@`, `%lld`), ở mọi nhánh của dạng số nhiều và substitution (Bài 28, xem [Bản địa hoá nâng cao](bai-28-ban-dia-hoa.md#kiểm-tra-bản-dịch-trên-ci)). Chạy trên máy bằng `python ci/check-translations.py`; test của chính script: `python ci/test-check-translations.py`.

## Trên máy Windows

### Cài (một lần)

1. Cài Swift cho Windows như hướng dẫn [Chạy unit test trên Windows](test-tren-windows.md): SwiftLint cần thư viện SourceKit đi kèm bộ Swift.
2. Tải từ trang Release chính thức trên GitHub, đúng phiên bản ở bảng trên:
   - SwiftLint: `SwiftLint.amd64.zip` ở <https://github.com/realm/SwiftLint/releases>, giải nén ra `swiftlint.exe`.
   - SwiftFormat: `SwiftFormat.amd64.msi` ở <https://github.com/nicklockwood/SwiftFormat/releases>. Có thể giải nén mà không cần cài:
     ```powershell
     msiexec /a SwiftFormat.amd64.msi /qn TARGETDIR=C:\Users\<tên>\tools\swiftformat
     ```

### Chạy (ở thư mục gốc repo)

```powershell
swiftformat .
```

```powershell
swiftlint lint --strict
```

Lệnh đầu tự sửa định dạng. Lệnh sau liệt kê vấn đề còn lại. Chạy cả hai rồi commit là CI không đỏ vì lint.

### Lỗi hay gặp

- **`Loading sourcekitdInProc.dll failed`**: terminal chưa có thư mục của Swift trong `Path`. Mở terminal mới sau khi cài Swift.
- **Báo lỗi ở số dòng lớn hơn độ dài file, hàng trăm lỗi `comma`, `colon`**: file đang dùng xuống dòng CRLF. SwiftLint bản Windows đọc lệch vị trí khi file có chữ tiếng Việt và dùng CRLF. Repo có `.gitattributes` để git luôn checkout dạng LF. Nếu repo được clone trước khi có file đó, chạy một lần (đã commit hết thay đổi trước):
  ```powershell
  git rm -r --cached -q . ; git reset --hard
  ```

## Tắt một quy tắc tại một chỗ

Khi một chỗ cố ý vi phạm (ví dụ hàm chỉ chứa dữ liệu mẫu nên dài), tắt riêng dòng đó kèm lý do, đừng tắt cả quy tắc:

```swift
// swiftlint:disable:next function_body_length
static func sampleJobs(now: Date) -> [Job] {   // dài vì toàn là dữ liệu mẫu
```

`disable:next` chỉ áp cho **đúng dòng kế tiếp**: đặt nó ngay trên dòng `func`, sau các thuộc tính như `@MainActor` và sau comment tài liệu `///`.
