# Biểu đồ thống kê bằng Swift Charts (Bài 16)

[← README](../README.md)

Cuối tab **Máy chủ** có mục **Thống kê**: tỉ lệ build thành công, thời gian chạy trung bình và hai biểu đồ.

- **Thời gian chạy (phút)**: mỗi cột là một trong 10 job xong gần nhất, tô màu theo kết quả (thành công, lỗi, đã huỷ). Vạch đứt là thời gian trung bình.
- **Kết quả theo ngày**: 7 ngày gần nhất, mỗi ngày một cột xếp chồng: phần xanh là job thành công, đỏ là lỗi, xám là đã huỷ.

Biểu đồ vẽ bằng **Swift Charts**, framework của Apple có từ iOS 16 (thêm `SectorMark` cho biểu đồ tròn từ iOS 17). Không cần thư viện ngoài: `import Charts` là đủ, Xcode tự liên kết framework.

## Các mảnh ghép

| Mảnh ghép | File | Làm gì |
| --- | --- | --- |
| Logic thuần | `Packages/CIKit/Sources/CIFeatures/Status/BuildStats.swift` | Bỏ job chưa xong, chọn 10 job gần nhất, tính trung bình, nhóm theo ngày, tỉ lệ thành công. Chỉ import Foundation |
| Tải dữ liệu | `Packages/CIKit/Sources/CIFeatures/Status/StatusViewModel.swift` | Gọi `CIAPI.jobs` lấy 100 job gần nhất, tạo `BuildStats`. Tối đa 1 phút một lần |
| Vẽ | `Features/Status/BuildStatsSection.swift` | Mục "Thống kê": các dòng số liệu, chú thích màu, hai biểu đồ |
| Cấu hình | `Packages/CIKit/Sources/CIShared/AppConfig.swift` (`AppConfig.Stats`) | Số job (100), khoảng thời gian tải lại (60 giây) |

Không cần API mới trên máy chủ: thống kê tính từ chính danh sách job mà tab Job vẫn dùng (`GET /jobs?limit=100`).

## Swift Charts: ba khái niệm

### `Chart` chứa các **mark**

```swift
Chart {
    ForEach(runs) { run in
        BarMark(
            x: .value("Lần chạy", run.label),          // "#107"
            y: .value("Phút", run.duration / 60)
        )
        .foregroundStyle(run.outcome.color)
    }
    if let average {
        RuleMark(y: .value("Trung bình", average / 60))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
    }
}
```

Mỗi mark là một hình vẽ cho một điểm dữ liệu: `BarMark` (cột), `LineMark` (đường), `PointMark` (chấm), `AreaMark` (vùng), `RuleMark` (vạch ngang hoặc dọc qua cả biểu đồ), `SectorMark` (miếng của biểu đồ tròn, iOS 17). Trong `Chart { }` viết mark giống viết View trong `VStack { }`: dùng được `ForEach`, `if`, và trộn nhiều loại mark.

### `.value(_:_:)`: dữ liệu và tên của nó

`.value("Phút", run.duration / 60)` gói một giá trị kèm **tên** của nó. Tên không hiện trên biểu đồ (trừ khi bật chú thích), nhưng VoiceOver và Audio Graph dùng nó để đọc trục ("Phút"). Giá trị có thể là số, chuỗi (cột theo nhóm, như `"#107"`) hoặc ngày (`.value("Ngày", date, unit: .day)`).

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

Tab Máy chủ tự làm mới mỗi 5 giây (trạng thái, hàng đợi). Tải 100 job mỗi 5 giây thì quá nặng cho máy chủ, mà biểu đồ cũng ít khi đổi nhanh như vậy. `StatusViewModel.loadStatsIfNeeded` chỉ tải lại khi đã quá 60 giây (`AppConfig.Stats.refreshInterval`). Kéo để làm mới thì tải ngay (`load(forceStats: true)`).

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

Chữ trên trục dùng text style (`.caption`) nên to theo Dynamic Type. Chiều cao biểu đồ dùng `@ScaledMetric`: chữ to thì biểu đồ cao theo, cột vẫn còn chỗ. Chú thích màu dùng `ViewThatFits`: đủ chỗ thì xếp ngang, không đủ thì xếp dọc thay vì cắt chữ.

## Test

| Test | Ở đâu | Kiểm tra gì |
| --- | --- | --- |
| `Packages/CIKit/Tests/CIFeaturesTests/BuildStatsTests.swift` | Windows và CI | Bỏ job chưa xong, 10 job gần nhất, trung bình, nhóm theo ngày, tỉ lệ; dữ liệu demo đủ cho biểu đồ; ViewModel chỉ tải lại sau 1 phút |
| `CIAppUITests/StatsChartTests.swift` | Chỉ CI macOS | Cuộn tới mục Thống kê, thấy hai biểu đồ, cột #107 có nhãn và giá trị cho VoiceOver; ảnh `26-thong-ke`, `27-thong-ke-toi` (chế độ tối) |
| `CIAppUITests/AccessibilityAuditTests.swift` (`testAuditStatsCharts`) | Chỉ CI macOS | Cuộn tới mục Thống kê rồi chạy accessibility audit (tương phản, Dynamic Type, nhãn) |

Audit chỉ kiểm phần đang hiện trên màn hình, mà mục Thống kê nằm cuối tab Máy chủ, nên audit của tab Máy chủ (`testAuditOtherTabs`) không thấy nó. Vì vậy có thêm một bước audit riêng sau khi cuộn xuống.

Máy chủ demo có 40 job cũ trải đều 6 ngày trước, thời gian chạy khác nhau (7–14 phút) và vài job test lỗi, để biểu đồ có nội dung. Tổng số job vẫn là 48 như trước.

## Giới hạn

- Thống kê tính từ 100 job gần nhất, không phải toàn bộ lịch sử của máy chủ.
- Mất mạng thì mục Thống kê giữ số liệu lần tải trước (hoặc không hiện nếu chưa tải được lần nào); số liệu thống kê không được lưu offline.
- Biểu đồ chỉ để xem: chạm vào cột chưa mở được job. Muốn chọn cột thì dùng `.chartXSelection(value:)` (iOS 17) rồi mở `JobDetailView` cho job tương ứng.
