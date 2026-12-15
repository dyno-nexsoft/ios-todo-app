import Charts
import CIFeatures
import CINetworking
import CIShared
import SwiftUI

// Bài 16: biểu đồ bằng Swift Charts (framework của Apple, có từ iOS 16; SectorMark từ iOS 17).
// Số liệu tính sẵn trong BuildStats.swift (logic thuần, test được trên Windows); file này chỉ vẽ.

extension BuildOutcome {
    /// Cùng màu với icon trạng thái job (đạt tương phản ở cả chế độ sáng và tối, xem Tokens.swift).
    var color: Color { state.color }
}

/// Mục "Thống kê" ở cuối tab Máy chủ: tỉ lệ thành công, thời gian trung bình và hai biểu đồ.
struct BuildStatsSection: View {
    let stats: BuildStats
    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            if stats.isEmpty {
                Text("Chưa có job nào chạy xong.")
                    .foregroundStyle(Color.secondaryText)
            } else {
                LabeledContent("Tỉ lệ thành công") {
                    Text(verbatim: successRateText)
                        .foregroundStyle(Color.secondaryText)
                }
                if let average = stats.averageDuration {
                    LabeledContent("Thời gian chạy trung bình") {
                        Text(verbatim: JobFormat.duration(average, locale: locale))
                            .foregroundStyle(Color.secondaryText)
                    }
                }
                OutcomeLegend()
                if !stats.runs.isEmpty {
                    DurationChart(runs: stats.runs, average: stats.averageDuration, unit: stats.durationUnit)
                }
                DailyResultsChart(days: stats.days)
            }
        } header: {
            SectionHeader("Thống kê")
        } footer: {
            SectionHeader("Tính trên \(AppConfig.Stats.jobCount) job gần nhất.", isFooter: true)
        }
    }

    /// "86%" ("86 %" ở vùng Pháp). Chưa có job thành công hay lỗi thì "–".
    private var successRateText: String {
        LocaleFormat.percent(stats.successRate, locale: locale)
    }
}

/// Chú thích màu, dùng chung cho cả hai biểu đồ.
///
/// Tự vẽ thay cho chú thích có sẵn của Charts (`foregroundStyle(by:)`), để chữ dùng màu đạt
/// tương phản và co giãn theo Dynamic Type như các chữ khác trong app.
private struct OutcomeLegend: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // Cỡ chữ trợ năng: luôn xếp dọc. `ViewThatFits` vẫn chọn hàng ngang vì chữ trong Label được
                // phép xuống dòng, kết quả là từng chữ cái bị bẻ ("T / hành công", "L / ỗi").
                VStack(alignment: .leading, spacing: Spacing.xxs) { items }
            } else {
                // Đủ chỗ thì xếp ngang; không vừa thì xếp dọc (không bị cắt chữ).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.md) { items }
                    VStack(alignment: .leading, spacing: Spacing.xxs) { items }
                }
            }
        }
        .font(.footnote)
        // VoiceOver không cần chú thích màu: mỗi cột của biểu đồ đã đọc kèm kết quả.
        .accessibilityHidden(true)
    }

    private var items: some View {
        ForEach(BuildOutcome.allCases, id: \.self) { outcome in
            Label {
                Text(outcome.state.title)
            } icon: {
                Image(systemName: "circle.fill")
                    .foregroundStyle(outcome.color)
            }
        }
    }
}

/// Biểu đồ cột: thời gian chạy của các job xong gần nhất, tô màu theo kết quả, kèm vạch trung bình.
private struct DurationChart: View {
    let runs: [BuildStats.Run]
    let average: TimeInterval?
    /// Giây hay phút, tuỳ job dài nhất (xem `BuildStats.durationUnit`).
    let unit: BuildStats.DurationUnit
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Chiều cao lớn theo cỡ chữ, để chữ trên trục to ra vẫn còn chỗ cho cột.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Group {
                switch unit {
                case .seconds: Text("Thời gian chạy (giây)")
                case .minutes: Text("Thời gian chạy (phút)")
                }
            }
            .font(.headline)
            Text("Mỗi cột là một job đã xong, vạch đứt là thời gian trung bình.")
                .font(.footnote)
                .foregroundStyle(Color.secondaryText)

            Chart {
                ForEach(runs) { run in
                    BarMark(
                        x: .value("Lần chạy", run.label),
                        y: .value("Thời gian chạy", run.duration / unit.divisor)
                    )
                    .foregroundStyle(run.outcome.color)
                    // VoiceOver đọc từng cột: "Lần chạy #107, 5 phút, 30 giây, Lỗi"
                    .accessibilityLabel(label(for: run))
                    .accessibilityValue(Text(verbatim: "\(JobFormat.duration(run.duration, locale: locale)), \(String(localized: run.outcome.state.title))"))
                }
                if let average {
                    RuleMark(y: .value("Trung bình", average / unit.divisor))
                        .foregroundStyle(Color.primary)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .accessibilityLabel(Text("Thời gian chạy trung bình"))
                        .accessibilityValue(Text(verbatim: JobFormat.duration(average, locale: locale)))
                }
            }
            .chartXAxis {
                if dynamicTypeSize.isAccessibilitySize {
                    // `AxisMarks(values:)` không có tác dụng với trục dạng chữ: giữ mọi mốc, chỉ ghi chữ ở vài cột
                    let shown = sparseAxisLabels(runs.map(\.label))
                    AxisMarks { value in
                        AxisValueLabel {
                            if let label = value.as(String.self), shown.contains(label) {
                                Text(verbatim: label)
                                    .dynamicTypeSize(sparseAxisLabelSize)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(Color.secondaryText)
                    }
                } else {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.caption)
                            .foregroundStyle(Color.secondaryText)
                    }
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine()
                    AxisValueLabel()
                        .font(.caption)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            .frame(height: height)
        }
        .padding(.vertical, Spacing.xs)
        // `.contain`: giữ các cột là phần tử riêng cho VoiceOver, chỉ gắn identifier cho UI test.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.durationChart)
    }

    /// "Lần chạy #107" (cùng khoá dịch với màn chi tiết job). Không có số lần chạy thì đọc id.
    private func label(for run: BuildStats.Run) -> Text {
        if let runNumber = run.runNumber {
            Text("Lần chạy #\(runNumber)")
        } else {
            Text(verbatim: spokenIdentifier(run.id))
        }
    }
}

/// Biểu đồ cột xếp chồng: mỗi ngày một cột, chia theo thành công / lỗi / huỷ.
private struct DailyResultsChart: View {
    let days: [BuildStats.Day]
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Kết quả theo ngày")
                .font(.headline)

            Chart {
                ForEach(days) { day in
                    // Các cột cùng giá trị x được Charts tự xếp chồng lên nhau.
                    ForEach(BuildOutcome.allCases, id: \.self) { outcome in
                        BarMark(
                            x: .value("Ngày", shortName(day)),
                            y: .value("Số job", day.count(outcome))
                        )
                        .foregroundStyle(outcome.color)
                        .accessibilityLabel(Text(verbatim: "\(longName(day)), \(String(localized: outcome.state.title))"))
                        .accessibilityValue(Text("Số job: \(day.count(outcome))"))
                        // Phần có 0 job không hiện trên biểu đồ thì VoiceOver cũng bỏ qua.
                        .accessibilityHidden(day.count(outcome) == 0)
                    }
                }
            }
            .chartXAxis {
                if dynamicTypeSize.isAccessibilitySize {
                    // `AxisMarks(values:)` không có tác dụng với trục dạng chữ: giữ mọi mốc, chỉ ghi chữ ở vài cột
                    let shown = sparseAxisLabels(days.map(shortName))
                    AxisMarks { value in
                        AxisValueLabel {
                            if let label = value.as(String.self), shown.contains(label) {
                                Text(verbatim: label)
                                    .dynamicTypeSize(sparseAxisLabelSize)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(Color.secondaryText)
                    }
                } else {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.caption)
                            .foregroundStyle(Color.secondaryText)
                    }
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine()
                    AxisValueLabel()
                        .font(.caption)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            .frame(height: height)
        }
        .padding(.vertical, Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.dailyChart)
    }

    /// Nhãn trục: thứ viết tắt ("Th 2" / "Mon"). 7 ngày liên tiếp nên không bao giờ trùng nhau.
    private func shortName(_ day: BuildStats.Day) -> String {
        day.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
    }

    /// Cho VoiceOver: "Thứ Hai, 14 tháng 12".
    private func longName(_ day: BuildStats.Day) -> String {
        day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }
}

/// Nhãn trục ngang ở cỡ chữ trợ năng: chỉ cột đầu, giữa và cuối, chữ không to quá cỡ `.xxxLarge`
/// (`sparseAxisLabelSize`). Ghi nhãn mọi cột, chữ to hết cỡ, thì nhãn đè lên nhau thành một vệt không đọc được
/// và nhãn ở cột sát mép bị cắt mất nửa (thử ở cỡ chữ lớn nhất). Số liệu từng cột vẫn có cho VoiceOver.
private let sparseAxisLabelSize: ClosedRange<DynamicTypeSize> = .xSmall ... .xxxLarge

private func sparseAxisLabels(_ labels: [String]) -> [String] {
    guard labels.count > 3 else { return labels }
    return [labels[0], labels[labels.count / 2], labels[labels.count - 1]]
}


#Preview {
    List {
        BuildStatsSection(stats: BuildStats(jobs: DemoCIServer.sampleJobs(now: .now), now: .now))
    }
}
