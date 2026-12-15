# Snapshot test và performance test (Bài 22)

[← README](../README.md)

Hai loại test trong bài này trả lời hai câu hỏi mà unit test thường không trả lời được:

- **Snapshot test**: giao diện có bị đổi ngoài ý muốn không? Vẽ một view thành ảnh rồi so từng pixel với
  **ảnh mẫu** đã duyệt, lưu trong repo. Khác quá ngưỡng thì test đỏ, kèm ảnh khác biệt để biết khác ở đâu.
- **Performance test**: các đoạn code chạy trên dữ liệu lớn (lọc 10 000 job, đọc JSON lớn…) mất bao lâu?
  Có lỡ tay làm chậm đi gấp nhiều lần không?

## Snapshot test là gì, khác ảnh chụp màn hình của CI ở đâu

Repo đã có hai loại ảnh từ trước, nhưng cả hai chỉ để **người** xem:

| | Ảnh chụp màn hình (Bài 5…) | Snapshot test (bài này) |
| --- | --- | --- |
| Tạo bằng | UI test, `snapshot()` trong `UITestCase`; ảnh widget, Live Activity vẽ bằng `ImageRenderer` | `ImageRenderer` trong unit test (`CIAppTests/ComponentSnapshotTests.swift`) |
| Phạm vi | Cả màn hình, app chạy thật với máy chủ demo | Một thành phần (dòng job, widget…) với dữ liệu cố định |
| Ai kiểm tra | Người xem trong comment của PR | Máy so từng pixel với ảnh mẫu |
| Giao diện đổi | Ảnh mới thay ảnh cũ, test vẫn xanh | Test **đỏ**, đính kèm ảnh thực tế, ảnh mẫu, ảnh khác biệt |
| Lưu ở | `docs/screenshots/` (CI tự commit) | `CIAppTests/__Snapshots__/` (người commit sau khi duyệt) |

Ảnh chụp màn hình cho thấy app trông thế nào; snapshot test **canh** để nó không tự đổi. Ví dụ đổi một token
màu trong `Tokens.swift` cho nút bấm mà quên rằng icon trạng thái cũng dùng token đó: ảnh chụp màn hình vẫn
xanh, snapshot của huy hiệu trạng thái thì đỏ.

## Cách làm trong repo

```
CIAppTests/ComponentSnapshotTests.swift      view + dữ liệu cố định
        │
        ▼
CIAppTests/ViewSnapshot.swift                ImageRenderer (khung, scale, sáng/tối, cỡ chữ cố định)
        │                                    → vẽ lại vào CGContext sRGB → mảng byte RGBA
        ▼
Packages/CIKit/Sources/CISnapshot/           thuần Swift, chỉ Foundation (unit test chạy trên Windows):
  SnapshotVerifier                             có ảnh mẫu chưa? đang ghi lại? → so sánh → ghi file, báo kết quả
  ImageDiff                                    đếm pixel khác, ngưỡng, ảnh khác biệt
  PNGCodec + Inflate + Checksum                đọc/ghi PNG, giải nén DEFLATE, CRC-32, Adler-32
        │
        ▼
Swift Testing: Attachment.record (ảnh đính kèm), Issue.record (test đỏ)
```

### Vì sao tự viết, không dùng swift-snapshot-testing

Thư viện [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing) của Point-Free là
lựa chọn phổ biến và đầy đủ hơn nhiều (nhiều kiểu "ảnh": view, text, JSON; so sánh theo cảm nhận màu
`perceptualPrecision`; tích hợp sẵn với XCTest và Swift Testing). Dự án thật nên dùng nó.

Ở đây tự viết vì đây là repo học: toàn bộ (đọc/ghi PNG, so pixel, quyết định khi nào ghi ảnh mẫu) khoảng
1 100 dòng kể cả chú thích, đọc hiểu được hết. Phần thuần Swift còn chạy được trên Windows: tự viết luôn bộ giải nén
DEFLATE (theo `puff.c` của tác giả zlib), vì Foundation trên Windows/Linux không có API giải nén công khai.
Thư viện kia dùng UIKit/AppKit để đọc ảnh nên không có unit test nào chạy được trên Windows.

### Điều kiện cố định

Mọi thứ làm ảnh khác nhau giữa hai lần chạy đều phải cố định, nếu không test sẽ đỏ ngẫu nhiên:

| Yếu tố | Cố định bằng |
| --- | --- |
| Kích thước | `.frame(width:height:)` cho từng thành phần; ảnh luôn đúng số pixel đó |
| Mật độ điểm ảnh | `renderer.scale = 2` (không lấy theo màn hình của Simulator) |
| Sáng / tối | `.environment(\.colorScheme, …)`, mỗi thành phần chụp cả hai: `<tên>-sang.png`, `<tên>-toi.png` |
| Cỡ chữ | `.environment(\.dynamicTypeSize, .large)` (mặc định của iOS) |
| Ngôn ngữ, múi giờ, lịch | `vi_VN`, UTC, lịch Gregory UTC trong `environment` |
| Ngày giờ | Mốc cố định (`1_800_006_060`); không dùng `createdAt` ("25 phút trước" tính theo giờ thật); job đang chạy không có `startedAt`; Live Activity ở trạng thái đã xong (đồng hồ đứng yên) |
| Màu | Vẽ lại vào `CGContext` sRGB 8 bit, dù ảnh gốc của `ImageRenderer` là P3 hay 16 bit |
| Mạng, animation | Dữ liệu mẫu (`DemoCIServer.sampleJobs(now:)`), không gọi máy chủ; `ImageRenderer` vẽ đúng một khung hình |

Có hai thứ KHÔNG cố định được bằng `environment` và vẫn theo Simulator của CI: chữ định dạng bằng
`formatted()` (thời lượng "5 phút, 30 giây", phần trăm, tên thứ trên trục biểu đồ) dùng ngôn ngữ và múi
giờ của tiến trình, và tên dịch trong String Catalog. Vì vậy **ảnh mẫu phải được tạo trên chính CI**, không
phải trên một máy Mac cài ngôn ngữ khác.

### Ngưỡng sai lệch

Không so "giống hệt từng byte": cùng một view, nhưng bản Xcode hay bản iOS Simulator khác nhau có thể vẽ viền
chữ (anti-aliasing) lệch đôi chút. `SnapshotTolerance.standard` dùng hai ngưỡng:

- **Độ lệch màu** `maxColorDelta = 8`: một pixel chỉ tính là "khác" khi có kênh (đỏ, xanh lá, xanh dương,
  alpha) lệch hơn 8/255 (khoảng 3%). Lệch ít hơn là nhiễu khi vẽ, mắt không thấy.
- **Tỉ lệ pixel khác** `maxDifferentPixelRatio = 0,1%`: ảnh chỉ đỏ khi số pixel "khác" vượt 0,1% tổng số
  pixel. Ảnh dòng job 780×1 040 pixel được phép khác khoảng 800 pixel.

Không có con số "đúng", chỉ có đánh đổi: ngưỡng chặt bắt được thay đổi nhỏ nhưng hay đỏ khi máy CI đổi bản
Xcode; ngưỡng lỏng ít phiền nhưng có thể bỏ lọt. Với 0,1%, đổi màu, đổi bố cục, thêm/bớt một dòng đều bị
bắt; đổi **một ký tự** (khoảng 100–300 pixel ở scale 2) có thể lọt. Thành phần nào cần chặt hơn thì truyền
`tolerance:` riêng cho `ViewSnapshot.verify`.

Khi đỏ, thông báo cho biết đủ để đoán nguyên nhân mà chưa cần mở ảnh, ví dụ:

```
Ảnh dong-job-sang khác ảnh mẫu: 5210/811200 pixel lệch quá 8/255 (0.642%, ngưỡng 0.100%),
lệch màu lớn nhất 214/255, vùng khác x 64–702, y 296–344. Nếu thay đổi là cố ý, thay ảnh mẫu
bằng snapshots-failed/dong-job-sang.png trong artifact.
```

Ảnh khác biệt (`-khac-biet.png`) là ảnh mẫu đã làm nhạt thành xám, các pixel khác tô đỏ.

### Các thành phần được chụp

Chọn những thành phần ổn định, ít phụ thuộc thời gian và dữ liệu (`CIAppTests/ComponentSnapshotTests.swift`):

| Ảnh mẫu | Nội dung | Khung (điểm) |
| --- | --- | --- |
| `dong-job-sang/toi` | `JobRow` ở 5 trạng thái: đang chạy, đang chờ, thành công, lỗi, đã huỷ | 390 × 520 |
| `huy-hieu-trang-thai-sang/toi` | `JobStateIcon` và tên của 6 trạng thái (kể cả trạng thái lạ) | 260 × 300 |
| `widget-vua-sang/toi` | Widget cỡ vừa (`JobSummaryWidgetView`) với dữ liệu mẫu | 412 × 218 |
| `widget-tuong-tac-sang/toi` | Bài 27: widget nhỏ có nút "Đã xem", cạnh widget vừa đã bấm nút | 598 × 218 |
| `live-activity-sang/toi` | Live Activity trên màn hình khoá, job lỗi đã xong | 412 × 220 |
| `thong-ke-sang/toi` | Mục Thống kê (`BuildStatsSection`, Swift Charts) với dữ liệu mẫu | 390 × 760 |

Icon "đang chạy" có hiệu ứng nhấp nháy (`symbolEffect(.pulse)`, Bài 19). `ImageRenderer` không chạy
animation nên lẽ ra luôn vẽ khung hình đầu; nếu CI cho thấy ảnh này đổi giữa các lần chạy thì đó là nguyên
nhân, cần tắt hiệu ứng khi vẽ snapshot.

## Quy trình ảnh mẫu

### Lần đầu: chưa có ảnh mẫu

Ảnh mẫu phải tạo trên Simulator của CI (máy Windows không vẽ được SwiftUI). Vì vậy khi **chưa có** ảnh mẫu,
test không đỏ mà:

1. ghi ảnh vừa vẽ vào `CIAppTests/__Snapshots__/<tên>.png` (trên máy CI, không được commit) và vào
   `$SCREENSHOT_DIR/snapshots-new/<tên>.png`;
2. in "Chưa có ảnh mẫu …" ra log, đính kèm ảnh vào kết quả test.

`SCREENSHOT_DIR` là thư mục ảnh mà CI đã tải lên thành artifact `screenshots-<máy>`. Test của `CIAppTests`
chạy trên máy "unit test, luồng chính, thông báo", nên ảnh nằm trong artifact **`screenshots-flows`**, thư mục
con `snapshots-new/`. Sau đó:

1. Tải artifact `screenshots-flows` của lần chạy CI đó, giải nén.
2. Mở từng ảnh trong `snapshots-new/`, kiểm tra bằng mắt: đúng giao diện mong muốn, không bị cắt, không trống.
3. Chép chúng vào `CIAppTests/__Snapshots__/` và commit (ví dụ "Bài 22: ảnh mẫu snapshot đầu tiên").
4. Từ lần chạy sau, test so với ảnh mẫu và đỏ nếu khác.

Job đăng ảnh vào PR và job commit `docs/screenshots/` chỉ chép `*.png` ở thư mục gốc của artifact, nên các
thư mục con `snapshots-new/`, `snapshots-failed/` không lẫn vào ảnh giao diện.

### Khi đổi giao diện có chủ ý

Test đỏ. Artifact `screenshots-flows` có thư mục `snapshots-failed/` với mỗi ảnh đỏ ba file:
`<tên>.png` (ảnh thực tế), `<tên>-mau.png` (ảnh mẫu cũ), `<tên>-khac-biet.png`. Xem ảnh khác biệt, thấy đúng
là thay đổi mình muốn thì chép `<tên>.png` đè lên `CIAppTests/__Snapshots__/<tên>.png` và commit cùng PR.
Người review thấy ngay ảnh cũ và mới cạnh nhau trong diff của GitHub.

### Ghi lại toàn bộ ảnh mẫu

Khi cả loạt ảnh đổi vì lý do không phải code (máy CI lên bản Xcode mới, đổi font hệ thống…), bật biến môi
trường `SNAPSHOT_RECORD=1`: mọi snapshot ghi đè ảnh mẫu và chép vào `snapshots-new/`, không test nào đỏ.
Sau đó làm như "lần đầu" ở trên. Trên CI, biến có tiền tố `TEST_RUNNER_` được xcodebuild chuyển vào tiến trình
test (bỏ tiền tố), giống `TEST_RUNNER_SCREENSHOT_DIR`: workflow đặt `TEST_RUNNER_SNAPSHOT_RECORD=1` ở bước chạy
test, thường qua một input của `workflow_dispatch` để chỉ bật khi chạy tay. Nhớ tắt lại: lúc đang ghi, snapshot
test không kiểm tra gì cả.

### Khi có Mac

Chạy `CIAppTests` trong Xcode trên Simulator cùng loại với CI (cùng bản iOS, cùng ngôn ngữ). Lần đầu ảnh mẫu
được ghi thẳng vào `CIAppTests/__Snapshots__/` của repo (Simulator đọc/ghi được ổ đĩa của Mac); xem ảnh rồi
commit. Test đỏ thì Xcode hiện ba ảnh đính kèm trong Report navigator. Để ghi lại: Edit Scheme → Test →
Arguments → Environment Variables, thêm `SNAPSHOT_RECORD` = `1` (bỏ đi sau khi ghi xong). Ảnh tạo trên Mac
có thể lệch ảnh của CI vì các lý do ở mục "Điều kiện cố định": nếu CI đỏ, lấy ảnh của CI làm chuẩn.

## Performance test

`Packages/CIKit/Tests/CIPerformanceTests/` đo năm đường nóng, mỗi cái trên dữ liệu lớn tạo bằng công thức cố
định (`PerformanceFixtures.swift`, không ngẫu nhiên: lần nào cũng đo đúng một bộ dữ liệu):

| Đường nóng | Dữ liệu | Khi nào người dùng phải chờ |
| --- | --- | --- |
| `JobSearch.filter` (Bài 17) | 10 000 job, tìm "test sync" + lọc trạng thái Lỗi | Mỗi chữ gõ vào ô tìm kiếm |
| `BuildStats` (Bài 16) | 5 000 job | Mở tab Máy chủ, mỗi phút tải lại |
| `CIDate.makeDecoder().decode(JobPage.self, …)` | Trang JSON 5 000 job (khoảng 2 MB) | Tải danh sách job |
| `CIDate.parse` (Bài 29) | 10 000 chuỗi thời gian như máy chủ gửi | Một phần của việc đọc JSON |
| `LogExcerpt.tail` (Bài 24) | Log 50 000 dòng (khoảng 2,4 MB), có mã màu ANSI | Bấm "Tóm tắt bằng AI" |

Mỗi test (`measureHotPath` trong `MeasureHotPath.swift`):

1. Đo **một** lần bằng `ContinuousClock`, so với **ngưỡng thô** 5–10 giây. Ngưỡng rất rộng vì nó chạy trên
   mọi máy, kể cả bản debug trên máy CI chậm: nó chỉ để bắt kiểu lỗi "lỡ tay viết vòng lặp lồng nhau, chậm đi
   100 lần", không bắt chậm đi 10%.
2. Đo thêm cho đủ 5 lần, in trung vị, nhanh nhất, chậm nhất ra log. Có biến môi trường `PERF_REPORT_FILE`
   thì ghi thêm một dòng vào bảng Markdown trong file đó (CI có thể chép bảng vào tóm tắt của lần chạy).
3. Trên Apple: `measure(metrics: [XCTClockMetric(), XCTCPUMetric(), XCTMemoryMetric()])` của XCTest, 5 lần.
   Xcode hiện kết quả (thời gian, CPU, bộ nhớ) trong báo cáo test.

Mỗi test cũng kiểm tra kết quả (đúng số job tìm được, đúng 7 ngày thống kê…), để chắc phép đo đo đúng việc
cần đo, và để trình biên dịch không bỏ qua phép tính có kết quả không ai dùng.

Số đo tham khảo trên máy Windows (bản debug, `swift test`), sau Bài 29: lọc 10 000 job khoảng 16 ms, thống kê
5 000 job khoảng 60 ms, đọc 10 000 chuỗi thời gian khoảng 8 ms, đọc JSON 5 000 job khoảng 140 ms, cắt log
50 000 dòng khoảng 470 ms. Bản release nhanh hơn nhiều; chỉ nên so các con số đo trên cùng một máy, cùng một
kiểu build.

### Đo xong mới sửa: ví dụ đọc JSON

Trước Bài 29, đọc JSON 5 000 job mất khoảng 1,5 giây: con số đó đáng xem kỹ. Đo riêng từng phần trên cùng
máy: đọc JSON mà bỏ qua ngày giờ chỉ mất khoảng 0,1 giây; 14 000 lần `CIDate.parse` mất khoảng 1,5 giây.
Nguyên nhân: mỗi lần đọc một ngày, `CIDate.parse` tạo một `ISO8601DateFormatter` mới, mà tạo formatter tốn hơn
nhiều so với dùng nó (dùng lại một formatter: còn khoảng 0,5 giây). Cách sửa thường gặp là giữ sẵn một formatter dùng chung; trong Swift 6 cần chú ý vì
`ISO8601DateFormatter` không phải `Sendable`. Bài 22 chỉ đo, chưa sửa. Bài 29 sửa theo đúng số đo (và thấy
dùng lại formatter vẫn chưa đủ nhanh): xem [Tối ưu theo số đo](toi-uu-theo-so-do.md).

### Vì sao không đặt baseline trên CI

Trong Xcode, sau khi chạy `measure` có thể bấm "Set Baseline": lần sau chậm hơn baseline quá 10% thì test đỏ.
Baseline được lưu trong `*.xcodeproj/xcshareddata/xcbaselines/`, **theo từng máy**: mỗi baseline gắn với một
mã máy (loại CPU, số nhân, model) và một điểm đến (Simulator nào). Trên máy khác, Xcode không dùng baseline đó.

Máy macOS của GitHub Actions mỗi lần một máy ảo khác, dùng chung phần cứng với người khác, có lúc nhanh lúc
chậm 20–50% chỉ vì máy bên cạnh đang bận. Vì vậy:

- baseline đặt trên máy của mình không áp dụng trên CI (khác mã máy);
- dù có đặt được, ngưỡng 10% trên máy dùng chung sẽ đỏ ngẫu nhiên;
- `CIApp.xcodeproj` do XcodeGen sinh từ `project.yml`, mà baseline là dữ liệu Xcode tự ghi vào project, không
  khai báo được trong `project.yml`.

Nên trên CI chỉ **in số liệu** (log, và tóm tắt nếu bật `PERF_REPORT_FILE`) và giữ ngưỡng thô thật rộng.
So xu hướng qua nhiều lần chạy thì đọc tóm tắt của các lần chạy, không để test tự đỏ. Baseline chỉ hữu ích
trên một máy cố định: máy Mac của mình, hoặc một máy CI tự host luôn là cùng một máy.

### XCTest trên Windows/Linux khác gì

Performance test nằm trong package `CIKit` nên chạy cả trên Windows (`swift test`), Linux (`lint.yml`) và
Simulator (scheme `CIApp`). Nhưng XCTest ở Windows/Linux là bản khác (swift-corelibs-xctest), đã thử trực tiếp:

- chỉ có `measure(block:)`, không có `measure(metrics:)`, `XCTClockMetric`, `XCTMeasureOptions` (báo lỗi
  "cannot find 'XCTClockMetric' in scope"): phần đó nằm trong `#if canImport(Darwin)`;
- `measure(block:)` luôn đo 10 lần và **tự đánh đỏ** test khi độ lệch chuẩn của 10 lần đo lớn hơn 10% trung
  bình VÀ lớn hơn 0,1 giây (thử với khối lệnh ngủ 0,06 / 0,6 giây xen kẽ: "relative standard deviation …
  85.890% which is higher than the max allowed of 10.000%"). Trên máy CI dùng chung, đoạn code chạy khoảng
  1 giây rất dễ dao động như vậy: test sẽ đỏ ngẫu nhiên. Vì vậy ở đó không gọi `measure`, mà tự đo bằng
  `ContinuousClock` như bước 1, 2 ở trên.

Swift Testing không có `measure`. Trait `.timeLimit` của nó chỉ nhận đơn vị phút (`.minutes(1)`), quá thô cho
"dưới 1 giây"; vì vậy ngưỡng thô dùng `ContinuousClock` và `XCTAssertLessThan`.

### Khi có Mac: Instruments (Bài M2)

Performance test cho biết **bao lâu**, không cho biết **vì sao**. Ví dụ đọc JSON ở trên phải tự đo từng phần
mới ra nguyên nhân. Instruments trả lời câu "vì sao" trực tiếp:

- **Time Profiler**: hàm nào chiếm nhiều thời gian CPU nhất (trước Bài 29 sẽ thấy ngay phần đọc ngày giờ của
  `ISO8601DateFormatter`);
- **Allocations**, **Leaks**: cấp phát bộ nhớ, rò rỉ;
- **SwiftUI** instrument: view nào vẽ lại quá nhiều lần; **Hangs**: main thread bị chặn bao lâu.

Quy trình khi có Mac: performance test phát hiện chậm → Instruments tìm nguyên nhân → sửa → performance test xác
nhận nhanh hơn, và giữ lại để không chậm lại lần nữa. Đặt baseline trên chính máy Mac đó nếu muốn.

## Chạy ở đâu

| Test | Windows / Linux (`swift test`) | CI macOS (Simulator) |
| --- | --- | --- |
| `CISnapshotTests`: đọc/ghi PNG (dữ liệu do zlib thật tạo), giải nén DEFLATE, CRC-32, Adler-32, so ảnh, ngưỡng, quy trình ảnh mẫu (thư mục tạm) | ✅ | ✅ |
| `CIPerformanceTests`: bốn đường nóng, ngưỡng thô, in số đo | ✅ (tự đo) | ✅ (thêm `measure(metrics:)`) |
| `CIAppTests/ComponentSnapshotTests.swift`: vẽ 5 thành phần × sáng/tối, so với ảnh mẫu | ❌ | ✅ |

Chạy riêng hoặc bỏ qua performance test trên máy:

```powershell
swift test --package-path Packages/CIKit --filter CIPerformanceTests
swift test --package-path Packages/CIKit --skip CIPerformanceTests
```
