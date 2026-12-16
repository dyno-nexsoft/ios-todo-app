# Bài 29: Tối ưu theo số đo

[← Bài 28](bai-28-ban-dia-hoa.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 30 →](bai-30-khoi-phuc-trang-thai.md)

Bài 22 thêm performance test và tìm ra một chỗ chậm: đọc JSON một trang 5 000 job mất gần 2 giây trên Windows.
Bài này sửa chỗ đó theo đúng quy trình:

1. **Đo trước**, ghi lại con số.
2. **Tìm nguyên nhân** bằng phép đo, không đoán.
3. **Sửa**, so vài phương án rồi chọn một.
4. **Đo lại** trên cùng máy, cùng kiểu build.
5. **Khoá kết quả bằng test**: test đúng (cách mới cho cùng kết quả với cách cũ) và test để lần sau không lỡ
   tay quay lại cách chậm.

Code: `Packages/CIKit/Sources/CIModels/CIDate.swift`, `Packages/CIKit/Sources/CIFeatures/Status/BuildStats.swift`.
Test: `Packages/CIKit/Tests/CIModelsTests/CIDateFastPathTests.swift`,
`Packages/CIKit/Tests/CIPerformanceTests/HotPathPerformanceTests.swift`.

## Đo ở đâu, đo thế nào

Máy đo: Windows 11, CPU Intel Core thế hệ 12 (16 luồng), RAM 32 GB, Swift 6.4.3, **bản debug** (`swift test`).
Mỗi lần `swift test --package-path Packages/CIKit --filter CIPerformanceTests` đo mỗi đường nóng 5 lần và in
trung vị. Chạy lệnh đó 5 lần, lấy trung vị của 5 trung vị. Máy đang chạy việc khác cùng lúc nên từng lần dao
động khá mạnh (đọc JSON trước khi sửa: 1,49 đến 2,20 giây); trung vị của nhiều lần chạy bớt bị ảnh hưởng hơn.

Chỉ so các con số đo trên cùng một máy, cùng kiểu build. Bản release nhanh hơn nhiều, và máy CI khác hẳn:
CI Linux đo đọc JSON (code cũ) lúc 1,0 giây, lúc 2,8 giây ở hai lần chạy liền nhau.

## Số đo trước và sau

| Đường nóng | Trước | Sau | |
| --- | ---: | ---: | --- |
| Đọc JSON trang 5 000 job (2,2 MB) | 1,947 s | 138 ms | nhanh hơn khoảng 14 lần |
| Đọc 10 000 chuỗi thời gian (`CIDate.parse`) | khoảng 1,0–1,1 s | 7,9 ms | test mới của bài này |
| Thống kê (`BuildStats`) trên 5 000 job | 333 ms | 60 ms | chỗ chậm thứ hai, xem dưới |
| Lọc và tìm trong 10 000 job | 15,2 ms | 15,6 ms | không đổi |
| Cắt log 50 000 dòng cho AI | 460 ms | 474 ms | không đổi |

Hai dòng "không đổi" chênh nhau trong khoảng dao động của máy: đó là đối chứng, cho thấy cách đo đủ ổn để tin
hai dòng đầu.

## Tìm nguyên nhân

Bài 22 đã đoán là `CIDate.parse`. Trước khi sửa, đo để chứng minh (đo trong một test tạm, cùng dữ liệu):

| Phép đo | Trung vị |
| --- | ---: |
| Đọc JSON 5 000 job, `CIDate.parse` như cũ | 1,57 s |
| Đọc JSON 5 000 job, **bỏ qua** ngày giờ (trả một ngày cố định) | 0,108 s |
| 10 000 lần `CIDate.parse` (cách cũ) | 1,10 s |
| 10 000 lần chỉ tạo `ISO8601DateFormatter` và đặt `formatOptions`, không đọc | 3,5 ms |
| 10 000 lần đọc bằng **một** `ISO8601DateFormatter` dùng lại | 0,38 s |

Kết luận từ số đo:

- Trang JSON có 12 858 chuỗi thời gian (`created_at`, `started_at`, `finished_at`). Bỏ chúng đi thì đọc JSON
  chỉ còn 0,1 giây: **93% thời gian là đọc ngày giờ**.
- Tạo đối tượng formatter thì rẻ (3,5 ms). Cái đắt là **lần đọc đầu tiên** của mỗi formatter mới: tạo mới rồi
  đọc tốn 1,10 s, dùng lại chỉ 0,38 s, vậy khoảng 0,7 s là chi phí "lần đầu" (đoán: lúc đó formatter mới dựng
  bộ định dạng ICU bên dưới). Cách cũ tạo formatter mới cho mỗi chuỗi nên lần nào cũng trả giá đó.
- Dùng lại một formatter cũng chỉ nhanh hơn khoảng 3 lần (0,38 s): trên Windows, chính việc đọc bằng ICU vẫn
  chậm. Nên "giữ một formatter dùng chung", cách sửa hay gặp nhất, không đủ.

Mọi chỗ dùng `CIDate`: `CIDate.makeDecoder()` trong `HTTPCIClient.decode` (mọi câu trả lời của máy chủ) và
`ServerStatus.lenientJobs` (mỗi job đang chạy/đang chờ một lần decode), và từ Bài 32 thêm `StatusStreamEvent`
(mỗi sự kiện của luồng trạng thái SSE); `CIDate.parse` chỉ được gọi từ
`makeDecoder`. Nên sửa `CIDate.parse` là sửa cho cả app.

## Các phương án

| Phương án | 10 000 chuỗi | An toàn Swift 6 | Giống hệt cách cũ? |
| --- | ---: | --- | --- |
| Cũ: `ISO8601DateFormatter` mới mỗi lần | 1,10 s | Có (formatter không ra khỏi hàm) | — |
| Dùng lại một `ISO8601DateFormatter` | 0,38 s | Phải tự lo | Có |
| `Date.ISO8601FormatStyle` | 9–29 ms | Có (`Sendable`) | **Không** |
| Tự đọc định dạng cố định, lạ thì về cách cũ | 7,9 ms | Có (hàm thuần) | Có |

**Dùng lại formatter.** `ISO8601DateFormatter` là class, không `Sendable`; Swift 6 không cho để nó trong
`static let` dùng chung giữa các luồng. Có ba cách: khoá (`NSLock`; `Mutex` của module `Synchronization` thì cần
iOS 18, mà app chạy từ iOS 17), formatter riêng cho mỗi luồng (`Thread.current.threadDictionary`), hoặc
`nonisolated(unsafe)` và tự chịu trách nhiệm về an toàn luồng (cách cũ còn đổi `formatOptions` giữa hai lần
đọc: chắc chắn không an toàn khi dùng chung, phải tách thành hai formatter). Phức tạp hơn mà chỉ nhanh hơn 3 lần.

**`Date.ISO8601FormatStyle`** (iOS 15+, `Sendable` vì là struct): nhanh, nhưng đọc **khác** formatter cũ ở
vài chuỗi, đã thử trên Windows:

| Chuỗi | Formatter cũ | `ISO8601FormatStyle` |
| --- | --- | --- |
| `2026-12-13T23:59:60Z` (giây 60) | `nil` | đọc được |
| `2026-12-13T19:09:21+23:59`, `+24:00` | đọc được | `nil` |
| ` 2026-12-13T19:09:21Z` (khoảng trắng đầu) | đọc được | `nil` |
| `…21.123Z` | `…961.123` | `…961.1230001` (sai số dấu phẩy động) |

Máy chủ không gửi những chuỗi đó, nhưng đổi hành vi một cách âm thầm chỉ để nhanh hơn là thứ bài này muốn
tránh. Ngoài ra cách mới vẫn phải cắt phần lẻ còn 3 chữ số như cũ, nếu không sẽ giữ cả micro giây
(`.6682858` thay vì `.668`).

**Tự đọc định dạng cố định (đã chọn).** Máy chủ luôn gửi một khuôn: `yyyy-MM-ddTHH:mm:ss`, có hoặc không phần
lẻ của giây, múi giờ `Z` hoặc `±HH:mm`. `CIDate.parseFixedFormat` đọc khuôn đó bằng cách đếm từng byte, tự tính
số ngày từ 1970 (thuật toán `days_from_civil`), cộng giờ phút giây, trừ múi giờ, rồi cộng mili giây (cắt, không
làm tròn, giống `normalizedFraction`). Chuỗi lệch khuôn dù một ký tự, hoặc giá trị không chắc hợp lệ (ngày
30/2, giờ 24, giây 60, năm trước 1583, múi giờ quá ±14:00), thì trả `nil` và **để cách cũ quyết định**:

```swift
static func parse(_ text: String) -> Date? {
    parseFixedFormat(text) ?? parseWithFormatter(text)
}
```

Nhờ vậy không cần chứng minh cách mới giống cách cũ ở mọi chuỗi trên đời, chỉ cần giống ở những chuỗi đường
nhanh nhận. Đó là việc test làm được. Cách này còn là hàm thuần: không có trạng thái dùng chung, không cần khoá,
chạy trên mọi phiên bản iOS.

Đổi lại: thêm khoảng 100 dòng code tự viết phải test kỹ, và nếu một ngày máy chủ đổi định dạng (ví dụ bỏ dấu `:`
trong múi giờ) thì app vẫn đọc đúng nhưng chậm lại như cũ. Test `serverFormatUsesFastPath` liệt kê các định dạng
máy chủ đang gửi để thấy ngay khi đó.

## Khoá kết quả bằng test

`CIModelsTests/CIDateFastPathTests.swift` (chạy cả trên Windows, Linux và Mac, mỗi nơi so với formatter của
chính nó):

- `serverFormatUsesFastPath`: các định dạng máy chủ gửi **phải** đi đường nhanh. Đây là test khoá tối ưu, không
  dựa vào đồng hồ: lỡ tay sửa làm đường nhanh từ chối các chuỗi này thì test đỏ ngay, dù máy nhanh hay chậm.
- `unusualStringsFallBack`: 21 chuỗi lạ (30/2, 24:00, giây 60, `+0700`, chữ thường, khoảng trắng, chữ số toàn
  chiều rộng, chuỗi rỗng…): đường nhanh không nhận, và kết quả cuối (kể cả `nil`) giống cách cũ.
- `manyGeneratedStringsMatchFormatter`: 3 000 chuỗi tạo bằng bộ sinh số có hạt giống cố định (năm 1583–2400,
  9 kiểu phần lẻ, 10 múi giờ, lẫn ngày/giờ sai): mọi chuỗi cho cùng kết quả với cách cũ; hơn 2 000 chuỗi đi
  đường nhanh.

"Cùng kết quả" nghĩa là cùng mili giây và lệch dưới 1 micro giây. Trên Windows hai cách cho đúng cùng một số
`Double` (đã so 2 000 chuỗi bằng `==`), nhưng test không đòi `==`: formatter của Apple có thể tính phần lẻ theo
cách khác và lệch ở chữ số cuối cùng của `Double`, mà đó không phải lỗi.

Performance test (`CIPerformanceTests`):

- Thêm `testParsingTenThousandDates`: đo riêng việc đọc 10 000 chuỗi thời gian.
- Ngưỡng thô của `testDecodingLargeJobPage` siết từ 20 xuống **5 giây**. Vì sao không siết sát hơn, ví dụ 0,5
  giây? Ngưỡng thô so **một** lần đo, trên mọi máy: bản debug trên Simulator, máy CI dùng chung có lúc chậm gần
  3 lần (1,0 s và 2,8 s ở trên). 5 giây vẫn gấp khoảng 35 lần số đo bây giờ trên Windows, đủ để không đỏ ngẫu
  nhiên, mà vẫn bắt được lỗi kiểu "chậm đi 100 lần". Bắt lỗi "quay lại cách đọc chậm" là việc của
  `serverFormatUsesFastPath`, không phải của đồng hồ: trên CI Linux, cách cũ có lần chỉ mất 1,0 giây, ngưỡng
  nào bắt được nó cũng sẽ đỏ ngẫu nhiên ở lần máy chậm.

## Chỗ chậm thứ hai: `BuildStats`

Cùng bảng số đo cho thấy thống kê 5 000 job mất 333 ms trên Windows, trong khi CI Linux chỉ 13–22 ms. Đọc code:

```swift
// Trước
let index = days.firstIndex(where: { $0.date == calendar.startOfDay(for: date) })
```

`calendar.startOfDay(for: date)` nằm **trong** closure nên được tính lại cho từng ngày được so (tới 7 lần cho
mỗi job). Đo riêng: 3 572 lần `startOfDay` (một lần cho mỗi job đã xong) mất khoảng 45–58 ms trên Windows, tức
vài chục micro giây mỗi lần. Sửa: tính một lần trước khi tìm:

```swift
// Sau
let day = calendar.startOfDay(for: date)
guard let index = days.firstIndex(where: { $0.date == day }) else { continue }
```

Kết quả: 333 ms → 60 ms, gần bằng đúng chi phí của 3 572 lần `startOfDay`. Đổi chỗ một hàm thuần ra ngoài vòng
lặp không đổi kết quả; các test `BuildStatsTests` có sẵn (nhóm theo ngày, ngoài khoảng 7 ngày…) vẫn xanh. Trên
Linux `BuildStats` vốn chỉ mất 13–22 ms nên lợi ít hơn, trên iPhone thì chưa đo; bài học chung là đừng đặt phép tính đắt mà không đổi vào
trong closure chạy lặp lại.

Chỗ còn lại đáng để ý: cắt log 50 000 dòng mất khoảng 450 ms trên Windows, 160–280 ms trên CI Linux. Chậm
nhưng chỉ chạy khi bấm "Tóm tắt bằng AI", và không có nguyên nhân rõ như hai chỗ trên: chưa sửa.

## Kiểm tra trên CI

Bài này chỉ sửa package `CIKit`, nên mọi kiểm tra chạy bằng `swift test`, không cần Mac:

| Kiểm tra | Ở đâu | Chạy trên |
| --- | --- | --- |
| Đường nhanh cho cùng kết quả với cách cũ, định dạng máy chủ phải đi đường nhanh | `CIModelsTests/CIDateFastPathTests.swift` | Windows; job `swift test (logic)` của `lint.yml` (Linux) |
| `BuildStats` vẫn đúng sau khi đưa `startOfDay` ra ngoài | `CIFeaturesTests/BuildStatsTests.swift` | như trên |
| Số đo và ngưỡng thô (5 giây cho đọc JSON và 10 000 chuỗi thời gian) | `CIPerformanceTests/HotPathPerformanceTests.swift` | như trên; bảng số đo nằm ở mục "Số đo hiệu năng" trong trang tóm tắt của lần chạy |

Không có ảnh chụp màn hình nào đổi: giao diện giữ nguyên, chỉ nhanh hơn. Số đo trên CI chỉ để xem (máy dùng chung,
dao động mạnh), không dùng để so trước/sau.

## Khi có Mac (Bài M2)

Trên Windows phải tự chia nhỏ phép đo mới tìm ra nguyên nhân. Instruments (Time Profiler) trên Mac chỉ thẳng
hàm tốn thời gian, và đo được bản release trên iPhone thật: lúc đó nên đo lại cả hai chỗ của bài này, vì số đo
trên Windows (ICU của Windows, bản debug) không nói được trên iPhone nhanh lên bao nhiêu.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [HotPathPerformanceTests.swift](../Packages/CIKit/Tests/CIPerformanceTests/HotPathPerformanceTests.swift): các đường nóng được đo và ngưỡng thô `limit:` của từng cái.
2. [MeasureHotPath.swift](../Packages/CIKit/Tests/CIPerformanceTests/MeasureHotPath.swift): so lần đầu với ngưỡng thô, đo thêm vài lần, in trung vị.
3. [CIDate.swift](../Packages/CIKit/Sources/CIModels/CIDate.swift): `parse` = `parseFixedFormat ?? parseWithFormatter`; `FixedFormatReader.read` đọc từng byte và trả `nil` khi không chắc.
4. [CIDateFastPathTests.swift](../Packages/CIKit/Tests/CIModelsTests/CIDateFastPathTests.swift): ba cách khoá kết quả (định dạng máy chủ, chuỗi lạ, 3 000 chuỗi sinh ngẫu nhiên có hạt giống).
5. [BuildStats.swift](../Packages/CIKit/Sources/CIFeatures/Status/BuildStats.swift): bước 3 (nhóm theo ngày), `startOfDay` tính một lần ngoài `firstIndex`.
6. [BuildStatsTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/BuildStatsTests.swift): `groupsByDayOldestFirst` giữ kết quả không đổi khi tối ưu.

**Bài tập:**

1. *Tự đo.* Chạy `swift test --package-path Packages/CIKit --filter CIPerformanceTests` ba lần, ghi trung vị của
   "Đọc JSON trang 5 000 job" và "Đọc 10 000 chuỗi thời gian". So với bảng "Số đo trước và sau": dao động giữa các lần
   lớn cỡ nào trên máy của bạn?
   Gợi ý: tìm các dòng có tên đường nóng và chữ "trung vị" trong kết quả; lấy trung vị của các lần chạy, đừng lấy lần nhanh nhất.
2. *Quay lại cách chậm: đồng hồ có bắt được không?* Trong `CIDate.parse`, thay thân hàm bằng `parseWithFormatter(text)`.
   Chạy lại lệnh ở bài 1 rồi `--filter CIDateFastPathTests`. Số đo đổi thế nào, có test nào đỏ không? Hoàn tác.
   Gợi ý: chậm đi nhiều lần nhưng vẫn dưới ngưỡng 5 giây, và `serverFormatUsesFastPath` gọi thẳng `parseFixedFormat`:
   đây là lý do bài này khoá "đường nhanh phải được dùng" bằng test riêng, còn ngưỡng thô chỉ bắt lỗi chậm đi hàng trăm lần.
3. *Làm hỏng đường nhanh.* Trong `FixedFormatReader.read`, bỏ điều kiện `hour <= 23` ở `guard` cuối. Chạy
   `--filter CIDateFastPathTests`: test nào đỏ, với chuỗi nào? Hoàn tác.
   Gợi ý: xem tham số `"2026-12-13T24:00:00Z"` của `unusualStringsFallBack`: đường nhanh không được nhận chuỗi nó không chắc.
4. *Mở rộng: múi giờ không có dấu `:`.* Cho đường nhanh đọc thêm `+0700`. Chuyển `"2026-12-13T19:09:21+0700"` từ danh sách
   của `unusualStringsFallBack` sang danh sách của `serverFormatUsesFastPath`, rồi sửa phần đọc múi giờ cho test xanh.
   Gợi ý: hiện code đòi `:` ở `index + 3` và nhảy `index += 6`; không có `:` thì phút nằm ở `index + 3` và chỉ nhảy 5.
   Nhớ giữ `"+07"` (chỉ có giờ) vẫn trả `nil`.

**Tự kiểm tra:**

1. Số đo nào chứng minh nguyên nhân là đọc ngày giờ, trước khi sửa dòng code nào?
2. Vì sao không chọn `Date.ISO8601FormatStyle` dù nó nhanh và `Sendable`?
3. Đường nhanh trả `nil` nghĩa là gì? Vì sao thiết kế này dễ chứng minh đúng hơn việc thay hẳn cách cũ?
4. Vì sao ngưỡng thô là 5 giây chứ không phải 0,5 giây?
5. Lỗi trong `BuildStats` trước khi sửa là gì, và vì sao `BuildStatsTests` không bắt được nó?
