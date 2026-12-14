// SwiftUI chỉ có trên nền tảng Apple: trên Windows/Linux (`swift test`) `#if` bỏ cả file, module CIWidgetUI rỗng.
#if canImport(SwiftUI)
import CIModels
import SwiftUI

// Giao diện của widget, dùng chung cho widget extension (CIAppWidget/) và unit test của app
// (CIAppTests/WidgetSnapshotTests.swift vẽ view này thành ảnh 19, 20).
//
// Chỉ import SwiftUI, không import WidgetKit: phần riêng của widget (nền `containerBackground`,
// `widgetURL`, đọc cỡ widget từ `widgetFamily`) nằm ở CIAppWidget/JobSummaryWidget.swift.
// Màu dùng màu hệ thống: extension không có DesignSystem/Tokens.swift của app.

/// Cỡ widget. Tự định nghĩa thay vì dùng `WidgetFamily` của WidgetKit để view không phụ thuộc
/// ngữ cảnh widget và vẽ được ở bất kỳ đâu.
public enum JobSummaryWidgetLayout: Sendable {
    case small
    case medium

    /// Kích thước widget trên iPhone màn 6,7 inch (điểm), dùng khi vẽ ảnh trong unit test.
    public var size: CGSize {
        switch self {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 364, height: 170)
        }
    }
}

/// Nội dung widget: số job đang chạy, đang chờ, job lỗi gần nhất.
/// `summary == nil`: app chưa ghi bản tóm tắt nào (chưa mở app, hoặc không có App Group).
public struct JobSummaryWidgetView: View {
    public let summary: JobSummary?
    public let layout: JobSummaryWidgetLayout

    public init(summary: JobSummary?, layout: JobSummaryWidgetLayout) {
        self.summary = summary
        self.layout = layout
    }

    public var body: some View {
        Group {
            if let summary {
                switch layout {
                case .small: small(summary)
                case .medium: medium(summary)
                }
            } else {
                emptyState
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Cỡ nhỏ

    private func small(_ summary: JobSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Spacer(minLength: 0)
            counters(summary)
            Spacer(minLength: 0)
            failureLine(summary.latestFailure)
        }
    }

    // MARK: - Cỡ vừa

    private func medium(_ summary: JobSummary) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                header
                Spacer(minLength: 0)
                counters(summary)
            }
            .frame(maxHeight: .infinity, alignment: .topLeading)

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                if let failure = summary.latestFailure {
                    Text("Lỗi gần nhất")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(failure.label) · Lỗi")
                        .font(.headline)
                        .foregroundStyle(.red)
                    Text(verbatim: failure.title)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    if let message = failure.message {
                        Text(verbatim: message)
                            .font(.caption)
                            .lineLimit(3)
                    }
                } else {
                    failureLine(nil)
                }
                Spacer(minLength: 0)
                Text("Cập nhật \(summary.updatedAt, style: .time)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Thành phần

    private var header: some View {
        Label("Job CI", systemImage: "hammer.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func counters(_ summary: JobSummary) -> some View {
        HStack(alignment: .top, spacing: 14) {
            counter(summary.running, title: "Đang chạy", color: .blue)
            counter(summary.queued, title: "Đang chờ", color: .orange)
        }
    }

    private func counter(_ value: Int, title: LocalizedStringKey, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(color)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        // VoiceOver đọc "2, Đang chạy" một lần thay vì hai phần rời
        .accessibilityElement(children: .combine)
    }

    /// "#107 · Lỗi", hoặc "Không có job lỗi".
    @ViewBuilder
    private func failureLine(_ failure: JobSummary.Failure?) -> some View {
        if let failure {
            Label {
                Text("\(failure.label) · Lỗi")
            } icon: {
                Image(systemName: "xmark.octagon.fill")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.red)
            .lineLimit(1)
        } else {
            Label("Không có job lỗi", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
                .lineLimit(1)
        }
    }

    /// Chưa có dữ liệu: nói rõ cần làm gì thay vì để widget trống.
    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "tray")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Chưa có dữ liệu")
                .font(.headline)
            Text("Mở app CI để tải danh sách job.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("Nhỏ") {
    JobSummaryWidgetView(
        summary: JobSummary(
            running: 1, queued: 1,
            latestFailure: .init(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: "2 tests failed"),
            updatedAt: .now),
        layout: .small)
        .padding()
        .frame(width: 170, height: 170)
}

#Preview("Chưa có dữ liệu") {
    JobSummaryWidgetView(summary: nil, layout: .medium)
        .padding()
        .frame(width: 364, height: 170)
}
#endif
