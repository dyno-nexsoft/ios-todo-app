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
    var body: some View {
        RowOrColumnLayout(spacing: Spacing.md, lineSpacing: Spacing.xxs) {
            // HStack chứ không `Label`: trong List của iOS 27, `Label` đặt trong layout tự viết làm dòng cao
            // bất thường và mất chữ (như ServiceRow, StatusView.swift).
            ForEach(BuildOutcome.allCases, id: \.self) { outcome in
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "circle.fill")
                        .foregroundStyle(outcome.color)
                    Text(outcome.state.title)
                }
            }
        }
        .font(.footnote)
        // VoiceOver không cần chú thích màu: mỗi cột của biểu đồ đã đọc kèm kết quả.
        .accessibilityHidden(true)
    }
}

/// Xếp ngang nếu mọi mục vừa một hàng mà không phải xuống dòng, không thì xếp dọc.
///
/// Thay cho `ViewThatFits { HStack; VStack }`: chữ trong Label được phép xuống dòng nên hàng ngang luôn
/// "vừa", ở cỡ chữ trợ năng từng chữ cái bị bẻ ("T / hành công"). Cũng không rẽ nhánh theo
/// `dynamicTypeSize`: đổi sang view khác khi chữ to ra làm audit trợ năng (đo lại đúng phần tử cũ) báo
/// chữ không co giãn và bị cắt. Layout này đo độ rộng tự nhiên (`.unspecified`) của từng mục.
private struct RowOrColumnLayout: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        if fitsInRow(sizes, width: proposal.width) {
            return CGSize(width: rowWidth(sizes), height: sizes.map(\.height).max() ?? 0)
        }
        let width = proposal.width ?? sizes.map(\.width).max() ?? 0
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + lineSpacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var point = bounds.origin
        if fitsInRow(sizes, width: bounds.width) {
            let height = sizes.map(\.height).max() ?? 0
            for (subview, size) in zip(subviews, sizes) {
                subview.place(at: CGPoint(x: point.x, y: point.y + (height - size.height) / 2),
                              proposal: ProposedViewSize(size))
                point.x += size.width + spacing
            }
        } else {
            let column = ProposedViewSize(width: bounds.width, height: nil)
            for subview in subviews {
                subview.place(at: point, proposal: column)
                point.y += subview.sizeThatFits(column).height + lineSpacing
            }
        }
    }

    private func rowWidth(_ sizes: [CGSize]) -> CGFloat {
        sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0))
    }

    private func fitsInRow(_ sizes: [CGSize], width: CGFloat?) -> Bool {
        guard let width else { return true }
        return rowWidth(sizes) <= width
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
