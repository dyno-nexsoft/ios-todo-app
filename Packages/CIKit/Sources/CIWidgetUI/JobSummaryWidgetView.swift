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
//
// Bài 27: nút "Đã xem" (widget tương tác). View này không import AppIntents: nút do người gọi đưa vào
// (`seenButton`). Widget đưa `Button(intent:)` chạy App Intent; unit test đưa một `Button` thường để vẽ
// ảnh. Không đưa nút (init cũ) thì widget vẽ y như Bài 11.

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
///
/// `SeenButton`: kiểu của nút "Đã xem" (Bài 27). Generic để view không phải biết nút chạy App Intent hay
/// không; không có nút thì là `EmptyView` (init chỉ có `summary` và `layout`).
public struct JobSummaryWidgetView<SeenButton: View>: View {
    public let summary: JobSummary?
    public let layout: JobSummaryWidgetLayout
    /// Id job lỗi người dùng đã bấm "Đã xem" (đọc từ App Group, xem SeenFailureStore trong CIModels).
    public let seenFailureID: String?
    /// Nút "Đã xem" cho job lỗi chưa xem. `nil`: widget không có nút.
    private let seenButton: ((JobSummary.Failure) -> SeenButton)?

    /// Widget có nút "Đã xem" (Bài 27).
    public init(
        summary: JobSummary?,
        layout: JobSummaryWidgetLayout,
        seenFailureID: String?,
        @ViewBuilder seenButton: @escaping (JobSummary.Failure) -> SeenButton
    ) {
        self.summary = summary
        self.layout = layout
        self.seenFailureID = seenFailureID
        self.seenButton = seenButton
    }

    /// Hiện có job lỗi nào, đã bấm "Đã xem" chưa.
    private var status: SeenFailureStatus {
        SeenFailureStatus(summary: summary, seenFailureID: seenFailureID)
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
            failureLine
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

            failureColumn(summary)
        }
    }

    /// Cột phải của widget vừa: job lỗi gần nhất (hoặc "Không có job lỗi") và giờ cập nhật.
    private func failureColumn(_ summary: JobSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            switch status {
            case .new(let failure):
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
                        // Có nút ở dòng dưới cùng thì bớt một dòng để vừa khung
                        .lineLimit(seenButton == nil ? 3 : 2)
                }
            case .seen(let failure):
                Text("Lỗi gần nhất")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                seenLabel(failure)
                    .font(.headline)
                Text(verbatim: failure.title)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            case .noFailure:
                noFailureLabel
            }
            Spacer(minLength: 0)
            if case .new(let failure) = status, let seenButton {
                HStack(alignment: .center, spacing: 8) {
                    updatedAt(summary)
                    Spacer(minLength: 0)
                    seenButton(failure)
                }
            } else {
                updatedAt(summary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Bấm "Đã xem": từ lúc bấm đến khi iOS vẽ xong khung hình mới, iOS vẽ phần này ở trạng thái "đang
        // chờ cập nhật". Chỉ có trong widget: ảnh vẽ bằng ImageRenderer (unit test) không có trạng thái đó.
        .invalidatableContent(seenButton != nil)
    }

    private func updatedAt(_ summary: JobSummary) -> some View {
        Text("Cập nhật \(summary.updatedAt, style: .time)")
            .font(.caption2)
            .foregroundStyle(.secondary)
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

    /// Dòng cuối của widget nhỏ: "#107 · Lỗi" (kèm nút "Đã xem" nếu có), "#107 · Đã xem", hoặc "Không có job lỗi".
    @ViewBuilder
    private var failureLine: some View {
        switch status {
        case .new(let failure):
            if let seenButton {
                HStack(alignment: .center, spacing: 6) {
                    failureLabel(failure)
                    Spacer(minLength: 0)
                    seenButton(failure)
                }
                .invalidatableContent()
            } else {
                failureLabel(failure)
            }
        case .seen(let failure):
            seenLabel(failure)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .invalidatableContent()
        case .noFailure:
            noFailureLabel
        }
    }

    /// "#107 · Lỗi" màu đỏ.
    private func failureLabel(_ failure: JobSummary.Failure) -> some View {
        Label {
            Text("\(failure.label) · Lỗi")
        } icon: {
            Image(systemName: "xmark.octagon.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.red)
        .lineLimit(1)
    }

    /// "#107 · Đã xem" màu xám: job lỗi vẫn còn đó, nhưng người dùng đã biết (Bài 27).
    private func seenLabel(_ failure: JobSummary.Failure) -> some View {
        Label {
            Text("\(failure.label) · Đã xem")
        } icon: {
            Image(systemName: "eye")
        }
        .foregroundStyle(.secondary)
    }

    private var noFailureLabel: some View {
        Label("Không có job lỗi", systemImage: "checkmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.green)
            .lineLimit(1)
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

/// Widget không có nút "Đã xem": vẽ y như Bài 11 (ảnh 19, 20 và snapshot "widget-vua" không đổi).
public extension JobSummaryWidgetView where SeenButton == EmptyView {
    init(summary: JobSummary?, layout: JobSummaryWidgetLayout) {
        self.summary = summary
        self.layout = layout
        seenFailureID = nil
        seenButton = nil
    }
}

/// Hình của nút "Đã xem" (Bài 27). Widget bọc nó trong `Button(intent:)`, unit test bọc trong `Button`
/// thường, nên ảnh trong test giống nút thật. Cỡ nhỏ chỉ có biểu tượng (dòng cuối của widget nhỏ hẹp).
public struct SeenButtonLabel: View {
    public let layout: JobSummaryWidgetLayout

    public init(layout: JobSummaryWidgetLayout) {
        self.layout = layout
    }

    public var body: some View {
        switch layout {
        case .small:
            Image(systemName: "checkmark")
                .font(.caption.weight(.bold))
                .frame(width: 26, height: 26)
                .background(Color.red.opacity(0.15), in: Circle())
                .foregroundStyle(.red)
                // Chỉ có biểu tượng: VoiceOver cần chữ để đọc
                .accessibilityLabel(Text("Đã xem"))
        case .medium:
            Label("Đã xem", systemImage: "checkmark")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.red.opacity(0.15), in: Capsule())
                .foregroundStyle(.red)
        }
    }
}

#Preview("Nhỏ") {
    JobSummaryWidgetView(
        summary: JobSummary(
            running: 1, queued: 1,
            latestFailure: .init(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: "2 tests failed"),
            updatedAt: .now
        ),
        layout: .small
    )
    .padding()
    .frame(width: 170, height: 170)
}

#Preview("Vừa, có nút Đã xem") {
    JobSummaryWidgetView(
        summary: JobSummary(
            running: 1, queued: 1,
            latestFailure: .init(id: "j-demo-107", runNumber: 107, title: "xcode.test", message: "2 tests failed"),
            updatedAt: .now
        ),
        layout: .medium,
        seenFailureID: nil
    ) { _ in
        Button {} label: { SeenButtonLabel(layout: .medium) }
            .buttonStyle(.plain)
    }
    .padding()
    .frame(width: 364, height: 170)
}

#Preview("Chưa có dữ liệu") {
    JobSummaryWidgetView(summary: nil, layout: .medium)
        .padding()
        .frame(width: 364, height: 170)
}
#endif
