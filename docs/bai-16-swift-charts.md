# Bài 16: Biểu đồ thống kê bằng Swift Charts

[← Bài 15](bai-15-swiftdata-offline.md) · [Lộ trình](lo-trinh-bai-hoc.md) · [Bài 17 →](bai-17-tim-kiem-va-chia-se.md)

Danh sách job chỉ cho thấy từng lần build riêng lẻ, không trả lời được câu hỏi "build có đang chậm dần không?" hay "dạo này lỗi nhiều hơn không?". Bài này gom 100 job gần nhất thành vài con số và hai biểu đồ, để nhìn một lần là thấy xu hướng.

Cuối tab **Máy chủ** có mục **Thống kê**: tỉ lệ build thành công, thời gian chạy trung bình và hai biểu đồ.

- **Thời gian chạy (phút)**: mỗi cột là một trong 10 job xong gần nhất, tô màu theo kết quả (thành công, lỗi, đã huỷ). Vạch đứt là thời gian trung bình.
- **Kết quả theo ngày**: 7 ngày gần nhất, mỗi ngày một cột xếp chồng: phần xanh là job thành công, đỏ là lỗi, xám là đã huỷ.

Biểu đồ vẽ bằng **Swift Charts**, framework của Apple có từ iOS 16 (thêm `SectorMark` cho biểu đồ tròn từ iOS 17). Không cần thư viện ngoài: `import Charts` là đủ, Xcode tự liên kết framework.

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Logic thuần | `Packages/CIKit/Sources/CIFeatures/Status/BuildStats.swift` | Bỏ job chưa xong, chọn 10 job gần nhất, tính trung bình, nhóm theo ngày, tỉ lệ thành công. Chỉ import Foundation |
| Tải dữ liệu | `Packages/CIKit/Sources/CIFeatures/Status/StatusViewModel.swift` | Gọi `CIAPI.jobs` lấy 100 job gần nhất, tạo `BuildStats`. Tối đa 1 phút một lần |
| Vẽ | `CIApp/Features/Status/BuildStatsSection.swift` | Mục "Thống kê": các dòng số liệu, chú thích màu, hai biểu đồ |
| Cấu hình | `Packages/CIKit/Sources/CIShared/AppConfig.swift` (`AppConfig.Stats`) | Số job (100), khoảng thời gian tải lại (60 giây) |

Không cần API mới trên máy chủ: thống kê tính từ chính danh sách job mà tab Job vẫn dùng (`GET /jobs?limit=100`).

## Swift Charts: ba khái niệm

### `Chart` chứa các **mark**

```swift
Chart {
    ForEach(runs) { run in
        BarMark(
            x: .value("Lần chạy", run.label),          // "#107"
            y: .value("Thời gian chạy", run.duration / unit.divisor)   // giây hoặc phút
        )
        .foregroundStyle(run.outcome.color)
    }
    if let average {
        RuleMark(y: .value("Trung bình", average / unit.divisor))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
    }
}
```

`unit` là `BuildStats.durationUnit`: job dài nhất dưới 2 phút thì trục dọc tính bằng **giây**, dài hơn thì bằng
**phút** (`divisor` là 1 hoặc 60). Máy chủ thật có job chỉ chạy 20 giây; vẽ theo phút thì trục chỉ ghi "0,2 / 0,4 /
0,6", rất khó đọc. Tiêu đề biểu đồ đổi theo: "Thời gian chạy (giây)" hoặc "Thời gian chạy (phút)".

Mỗi mark là một hình vẽ cho một điểm dữ liệu: `BarMark` (cột), `LineMark` (đường), `PointMark` (chấm), `AreaMark` (vùng), `RuleMark` (vạch ngang hoặc dọc qua cả biểu đồ), `SectorMark` (miếng của biểu đồ tròn, iOS 17). Trong `Chart { }` viết mark giống viết View trong `VStack { }`: dùng được `ForEach`, `if`, và trộn nhiều loại mark.

### `.value(_:_:)`: dữ liệu và tên của nó

`.value("Thời gian chạy", run.duration / unit.divisor)` gói một giá trị kèm **tên** của nó. Tên không hiện trên biểu đồ (trừ khi bật chú thích), nhưng VoiceOver và Audio Graph dùng nó để đọc trục ("Thời gian chạy"). Giá trị có thể là số, chuỗi (cột theo nhóm, như `"#107"`) hoặc ngày (`.value("Ngày", date, unit: .day)`).

### Trục, màu và chú thích

Charts tự vẽ trục, vạch lưới và chọn khoảng chia. Muốn đổi thì dùng `.chartXAxis { }` / `.chartYAxis { }`:

```swift
.chartYAxis {
    AxisMarks { _ in
        AxisGridLine()
        AxisValueLabel()
            .font(.caption)                       // text style: co giãn theo Dynamic Type
            .foregroundStyle(Color.secondaryText) // đủ tương phản (xem bên dưới)
    }
}
```

Màu cột có hai cách:

- `.foregroundStyle(by: .value("Kết quả", tên))`: Charts tự chọn màu cho từng nhóm và tự vẽ chú thích (legend). Đổi màu bằng `.chartForegroundStyleScale(domain:range:)`.
- `.foregroundStyle(màu)`: tự đặt màu cho từng mark. App dùng cách này để lấy đúng màu trạng thái job có sẵn (`JobState.color`), rồi tự vẽ chú thích bằng `Label` (`OutcomeLegend`), để chữ chú thích có màu đạt tương phản và co giãn theo cỡ chữ như mọi chữ khác.

## Cột xếp chồng

```swift
Chart {
    ForEach(days) { day in
        ForEach(BuildOutcome.allCases, id: \.self) { outcome in
            BarMark(x: .value("Ngày", shortName(day)),
                    y: .value("Số job", day.count(outcome)))
                .foregroundStyle(outcome.color)
        }
    }
}
```

Các `BarMark` có **cùng giá trị x** được Charts tự xếp chồng lên nhau (mặc định `stacking: .standard`). Muốn đặt cạnh nhau thì thêm `.position(by: .value("Kết quả", …))`; muốn mỗi cột cao bằng nhau, thể hiện tỉ lệ phần trăm thì dùng `stacking: .normalized`.

Trục ngang dùng chuỗi ("Th 2", "CN") chứ không dùng ngày: cột theo nhóm chuỗi luôn đủ 7 ngày theo đúng thứ tự, kể cả ngày không có job (cột cao 0).

Biểu đồ tròn (`SectorMark`, iOS 17) cũng thể hiện được tỉ lệ thành công/lỗi:

```swift
Chart(outcomes, id: \.self) { outcome in
    SectorMark(angle: .value("Số job", total(outcome)), innerRadius: .ratio(0.6), angularInset: 1.5)
        .foregroundStyle(outcome.color)
}
```

App chọn cột xếp chồng theo ngày vì cùng lúc thấy được tỉ lệ **và** xu hướng (hôm nay lỗi nhiều hơn hôm qua không). Tỉ lệ chung ghi bằng số ở dòng "Tỉ lệ thành công".

## Tính số liệu ở đâu

View không tính gì: `BuildStats` nhận mảng `Job` và trả ra sẵn các cột cần vẽ.

| Quy tắc | Vì sao |
| --- | --- |
| Bỏ job đang chạy, đang chờ, trạng thái lạ (`BuildOutcome(job.state) == nil`) | Chưa có kết quả, chưa có thời gian chạy |
| Cột thời gian cần cả `startedAt` và `finishedAt` | Job huỷ khi còn trong hàng đợi không có thời gian chạy (vẫn được đếm theo ngày) |
| 10 job xong gần nhất, xếp theo `finishedAt`, cũ bên trái | Nhiều cột hơn thì cột quá mảnh, nhãn "#107" chồng lên nhau |
| Trung bình không tính job bị huỷ | Huỷ giữa chừng nên thời gian không phản ánh một lần build thật |
| Tỉ lệ thành công = thành công / (thành công + lỗi) | Job huỷ thường do người dùng tự huỷ, không phải build hỏng |
| Nhóm theo ngày bằng `Calendar.startOfDay` | Ngày có giờ mùa hè dài 23 hoặc 25 giờ; chia 86 400 giây sẽ lệch |

`BuildStats` nhận `now` và `calendar` qua tham số, nên unit test cố định được "hôm nay" và múi giờ (UTC), kết quả như nhau trên mọi máy.

Thống kê chỉ tính trên **100 job gần nhất** (ghi ở chân mục). Máy chủ chạy nhiều job mỗi ngày thì cột của những ngày cũ có thể thiếu.

### Tải lại bao lâu một lần

Tab Máy chủ tự làm mới mỗi 5 giây (trạng thái, hàng đợi). Tải 100 job mỗi 5 giây thì quá nặng cho máy chủ, mà biểu đồ cũng ít khi đổi nhanh như vậy. `StatusViewModel.load(now:forceStats:)` chỉ tải lại thống kê khi đã quá 60 giây (`AppConfig.Stats.refreshInterval`). Kéo để làm mới thì tải ngay (`load(forceStats: true)`).

Số liệu mới bằng hệt số liệu cũ thì không gán lại (`if stats != newStats`), để SwiftUI không vẽ lại biểu đồ vô ích.

## Trợ năng

### VoiceOver đọc từng cột

Swift Charts biến mỗi mark thành một phần tử trợ năng. Không làm gì thêm thì VoiceOver đọc các giá trị trong `.value(...)`, kiểu "#107, 5,5", người nghe phải tự đoán đó là gì. App đặt câu dễ hiểu hơn cho từng mark:

```swift
BarMark(...)
    .accessibilityLabel(Text("Lần chạy #\(runNumber)"))
    .accessibilityValue(Text(verbatim: "5 phút, 30 giây, Lỗi"))
```

VoiceOver đọc: "Lần chạy #107, 5 phút, 30 giây, Lỗi". Phần cột xếp chồng có 0 job thì `.accessibilityHidden(true)`: không thấy trên biểu đồ thì VoiceOver cũng bỏ qua. Chú thích màu cũng bị ẩn với VoiceOver, vì mỗi cột đã đọc kèm kết quả.

Ngoài ra Swift Charts tự tạo **Audio Graph** cho biểu đồ: trong rotor của VoiceOver có mục Audio Graph để nghe mô tả biểu đồ và nghe dữ liệu thành chuỗi âm thanh cao thấp. Muốn tự mô tả (tên trục, khoảng giá trị, nhiều chuỗi dữ liệu) thì dùng `.accessibilityChartDescriptor(_:)` với một type theo protocol `AXChartDescriptorRepresentable`. App dùng mô tả mặc định.

### Màu đủ tương phản ở cả sáng và tối

Màu cột lấy từ token có sẵn trong `Tokens.swift`, mỗi màu có bản sáng và bản tối:

| Kết quả | Token | Sáng | Tối |
| --- | --- | --- | --- |
| Thành công | `successText` | #1E7A34 | #30D158 |
| Lỗi | `dangerText` | #D70015 | #FF6961 |
| Đã huỷ | `secondaryText` | #636366 | #AEAEB2 |

Các màu này đạt 4,5:1 trên nền (chuẩn cho chữ), dư so với 3:1 mà WCAG yêu cầu cho thành phần đồ hoạ như cột biểu đồ. Chữ trên trục mặc định dùng màu `.secondary` của hệ thống, chỉ khoảng 3–4:1 trên nền trắng, nên app đặt lại là `secondaryText`.

Màu không phải cách duy nhất để phân biệt (người mù màu khó phân biệt xanh và đỏ): VoiceOver đọc kết quả của từng cột, và dòng "Tỉ lệ thành công" ghi bằng số.

### Chữ lớn

Chữ trên trục dùng text style (`.caption`) nên to theo Dynamic Type. Chiều cao biểu đồ dùng `@ScaledMetric`: chữ to thì biểu đồ cao theo, cột vẫn còn chỗ. Chú thích màu dùng `ViewThatFits`: đủ chỗ thì xếp ngang, không đủ thì xếp dọc thay vì cắt chữ. Ở cỡ chữ trợ năng thì chú thích **luôn** xếp dọc: `ViewThatFits` vẫn chọn hàng ngang vì chữ trong `Label` được phép xuống dòng, và từng chữ cái bị bẻ ("T / hành công"). Cũng ở cỡ chữ trợ năng, trục ngang chỉ ghi nhãn ở cột đầu, giữa và cuối (`sparseAxisLabels`), chữ không to quá `.xxxLarge`: ghi nhãn mọi cột thì nhãn đè lên nhau. Số liệu từng cột vẫn có cho VoiceOver.

## Test

| Test | Ở đâu | Kiểm tra gì |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/BuildStatsTests.swift` | Windows và CI | Bỏ job chưa xong, 10 job gần nhất, trung bình, nhóm theo ngày, tỉ lệ; job ngắn vẽ theo giây, job dài theo phút (`shortJobsUseSeconds`, `longJobsUseMinutes`); dữ liệu demo đủ cho biểu đồ; ViewModel chỉ tải lại sau 1 phút |
| `CIAppUITests/StatsChartTests.swift` | Chỉ CI macOS | Cuộn tới mục Thống kê, thấy hai biểu đồ, cột #107 có nhãn và giá trị cho VoiceOver; ảnh `26-thong-ke`, `27-thong-ke-toi` (chế độ tối) |
| `CIAppUITests/AccessibilityAuditTests.swift` (`testAuditStatsCharts`) | Chỉ CI macOS | Cuộn tới mục Thống kê rồi chạy accessibility audit (tương phản, Dynamic Type, nhãn) |

Audit chỉ kiểm phần đang hiện trên màn hình, mà mục Thống kê nằm cuối tab Máy chủ, nên audit của tab Máy chủ (`testAuditOtherTabs`) không thấy nó. Vì vậy có thêm một bước audit riêng sau khi cuộn xuống.

Máy chủ demo có 40 job cũ trải đều 6 ngày trước, thời gian chạy khác nhau (7–14 phút) và vài job test lỗi, để biểu đồ có nội dung. Tổng số job vẫn là 48 như trước.

**CI kiểm tra bài này thế nào:** máy `flows` chạy `StatsChartTests.testStatusTabShowsCharts` (chụp `docs/screenshots/26-thong-ke.png`) và `testCaptureChartsInDarkMode` (chụp `27-thong-ke-toi.png`); máy `screenshots` chạy `AccessibilityAuditTests.testAuditStatsCharts`. Hai ảnh 26, 27 được đăng vào comment của PR, so với ảnh cũ là thấy biểu đồ đổi gì.

## Giới hạn

- Thống kê tính từ 100 job gần nhất, không phải toàn bộ lịch sử của máy chủ.
- Mất mạng thì mục Thống kê giữ số liệu lần tải trước (hoặc không hiện nếu chưa tải được lần nào); số liệu thống kê không được lưu offline.
- Biểu đồ chỉ để xem: chạm vào cột chưa mở được job. Muốn chọn cột thì dùng `.chartXSelection(value:)` (iOS 17) rồi mở `JobDetailView` cho job tương ứng.
- **Trên Windows** chỉ chạy được `BuildStats` và `StatusViewModel` (`swift test`). Framework Charts chỉ có trên nền tảng Apple, nên `BuildStatsSection.swift` chỉ được biên dịch trên CI macOS, và muốn xem biểu đồ thì xem ảnh 26, 27 của CI. Nghe VoiceOver đọc từng cột và Audio Graph thì cần iPhone thật ([Cài lên iPhone](cai-len-iphone.md)); không cần tài khoản Apple trả phí.

## Tự học lại bài này

**Đọc code theo thứ tự:**

1. [BuildStats.swift](../Packages/CIKit/Sources/CIFeatures/Status/BuildStats.swift): `BuildOutcome(_:)` bỏ job chưa xong, ba bước trong `init` (lọc, cột thời gian chạy, nhóm theo ngày), `successRate`.
2. [BuildStatsTests.swift](../Packages/CIKit/Tests/CIFeaturesTests/BuildStatsTests.swift): cách cố định `now` và lịch UTC để kết quả giống nhau trên mọi máy.
3. [StatusViewModel.swift](../Packages/CIKit/Sources/CIFeatures/Status/StatusViewModel.swift): `load(now:forceStats:)` chỉ tải thống kê khi đã quá `AppConfig.Stats.refreshInterval`, `if stats != newStats`.
4. [AppConfig.swift](../Packages/CIKit/Sources/CIShared/AppConfig.swift): `AppConfig.Stats` (100 job, 60 giây).
5. [BuildStatsSection.swift](../CIApp/Features/Status/BuildStatsSection.swift): `BarMark`, `RuleMark`, `.chartYAxis`, `@ScaledMetric`, nhãn VoiceOver cho từng mark.
6. [StatusView.swift](../CIApp/Features/Status/StatusView.swift): chỗ mục Thống kê được gắn vào tab Máy chủ (và cờ `statsEnabled` của Bài 20).

**Bài tập:**

1. **Phá để xem test nào bắt.** Trong `BuildStats.init`, đổi `let counted = runs.filter { $0.outcome != .cancelled }` thành `let counted = runs`. Chạy `swift test --package-path Packages/CIKit`: `averageSkipsCancelledRuns` đỏ.
   Gợi ý: tự tính lại trung bình của 600, 300 và 5 giây để hiểu con số test báo.
2. **Đổi số ngày.** Đổi `BuildStats.dayCount` từ 7 thành 14. `groupsByDayOldestFirst` đỏ, còn `emptyWhenNothingFinished` vẫn xanh.
   Gợi ý: so hai test, một test viết số 7 cố định, một test dùng hằng số `BuildStats.dayCount`. Bạn muốn test nào bắt được thay đổi này?
3. **Mở rộng.** Thêm `public var longestRun: Run?` (cột có `duration` lớn nhất) vào `BuildStats`, viết test mới trong `BuildStatsTests`. Muốn hiện lên màn hình thì thêm một dòng vào `BuildStatsSection`, thêm chuỗi mới vào `CIApp/Resources/Localizable.xcstrings` kèm bản tiếng Anh và chạy `python ci/check-translations.py`.
   Gợi ý: `runs.max(by:)`; trên CI, ảnh `26-thong-ke` sẽ có thêm dòng mới.
4. **Xem ảnh CI đổi.** Trong `BuildStatsSection.swift`, đổi chiều cao `@ScaledMetric ... height: CGFloat = 180` của biểu đồ thời gian chạy thành 120, đẩy nhánh lên. So ảnh `26-thong-ke` và `27-thong-ke-toi` trong comment PR với ảnh cũ trong `docs/screenshots/`.
   Gợi ý: xem `testAuditStatsCharts` còn xanh không; cột thấp quá thì nhãn trục có bị chồng nhau không.

**Tự kiểm tra:**

1. Mark là gì? Kể ba loại mark và khi nào dùng mỗi loại.
2. Tên trong `.value("Thời gian chạy", …)` không hiện trên biểu đồ thì dùng để làm gì?
3. Vì sao nhóm theo ngày bằng `Calendar.startOfDay` mà không chia cho 86 400 giây?
4. Vì sao tỉ lệ thành công và thời gian trung bình không tính job bị huỷ?
5. Tab Máy chủ làm mới mỗi 5 giây, sao thống kê chỉ tải lại mỗi 60 giây?

<details>
<summary>Gợi ý trả lời</summary>

1. Mark là hình vẽ cho một điểm dữ liệu trong `Chart { }`: `BarMark` cho cột (so sánh từng lần chạy), `RuleMark` cho vạch ngang qua cả biểu đồ (trung bình), `LineMark` cho xu hướng theo thời gian; `SectorMark` cho biểu đồ tròn (iOS 17).
2. VoiceOver và Audio Graph đọc tên đó làm tên trục; bật chú thích thì nó cũng hiện ra.
3. Ngày có giờ mùa hè dài 23 hoặc 25 giờ; chia 86 400 giây sẽ xếp job vào nhầm ngày.
4. Huỷ giữa chừng nên thời gian không phản ánh một lần build thật, và job huỷ thường do người dùng tự huỷ, không phải build hỏng.
5. Tải 100 job mỗi 5 giây quá nặng cho máy chủ, mà biểu đồ hiếm khi đổi nhanh như vậy. Kéo để làm mới thì vẫn tải ngay.

</details>
