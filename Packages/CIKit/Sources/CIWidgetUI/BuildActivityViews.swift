// SwiftUI chỉ có trên nền tảng Apple: trên Windows/Linux (`swift test`) `#if` bỏ cả file, module CIWidgetUI rỗng.
#if canImport(SwiftUI)
import CIModels
import SwiftUI

// Giao diện Live Activity, dùng chung cho widget extension (CIAppWidget/BuildLiveActivity.swift) và
// unit test của app (CIAppTests/LiveActivitySnapshotTests.swift vẽ thành ảnh 23, 24).
//
// Chỉ import SwiftUI, không import WidgetKit: phần riêng của Live Activity (`ActivityConfiguration`,
// `DynamicIsland`, `widgetURL`) nằm ở CIAppWidget/BuildLiveActivity.swift. Màu dùng màu hệ thống:
// extension không có DesignSystem/Tokens.swift của app.

public extension BuildActivityPhase {
    /// Tên trạng thái, dịch được. Cùng chữ với `JobState.title` của app nên dùng chung bản dịch.
    var title: LocalizedStringKey {
        switch self {
        case .queued: "Đang chờ"
        case .running: "Đang chạy"
        case .succeeded: "Thành công"
        case .failed: "Lỗi"
        case .cancelled: "Đã huỷ"
        case .unknown: "Không rõ"
        }
    }

    internal var symbolName: String {
        switch self {
        case .queued: "clock.fill"
        case .running: "hammer.fill"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .cancelled: "stop.circle.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .queued: .orange
        case .running: .blue
        case .succeeded: .green
        case .failed: .red
        case .cancelled, .unknown: .gray
        }
    }
}

/// Icon trạng thái.
struct BuildActivityIcon: View {
    let phase: BuildActivityPhase

    var body: some View {
        Image(systemName: phase.symbolName)
            .foregroundStyle(phase.color)
            .accessibilityLabel(Text(phase.title))
    }
}

/// Thời gian chạy. Đang chạy thì iOS TỰ đếm (`Text(timerInterval:)`), app không phải gửi bản cập nhật
/// mỗi giây. Đã xong thì đứng yên ở tổng thời gian chạy. Chưa chạy thì không hiện gì.
struct BuildActivityElapsed: View {
    let state: BuildActivityAttributes.ContentState

    var body: some View {
        if let start = state.startedAt {
            if let end = state.finishedAt, end >= start {
                // pauseTime: dừng đồng hồ ở lúc job xong
                Text(timerInterval: start...end, pauseTime: end, countsDown: false)
                    .monospacedDigit()
            } else {
                // Đếm lên từ lúc bắt đầu, không có điểm kết thúc
                Text(timerInterval: start...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
            }
        }
    }
}

// MARK: - Màn hình khoá

/// Live Activity trên màn hình khoá (và banner khi iPhone không có Dynamic Island).
public struct BuildActivityLockScreenView: View {
    public let attributes: BuildActivityAttributes
    public let state: BuildActivityAttributes.ContentState
    /// Quá `staleDate` mà chưa có bản cập nhật mới (app đã đóng).
    public var isStale = false

    public init(attributes: BuildActivityAttributes, state: BuildActivityAttributes.ContentState, isStale: Bool = false) {
        self.attributes = attributes
        self.state = state
        self.isStale = isStale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label("Build CI", systemImage: "hammer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                BuildActivityElapsed(state: state)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.trailing)
                    // Đồng hồ không có điểm kết thúc chiếm chỗ cho cả số giờ rất lớn: giới hạn bề ngang
                    .frame(maxWidth: 110, alignment: .trailing)
            }

            Text(verbatim: attributes.title)
                .font(.headline)
                .lineLimit(1)

            Label {
                Text(state.phase.title)
            } icon: {
                BuildActivityIcon(phase: state.phase)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(state.phase.color)

            if let line = state.lastLine {
                // Dòng log là dữ liệu của máy chủ, không dịch
                Text(verbatim: line)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if isStale, !state.phase.isFinished {
                Text("Chưa cập nhật. Mở app CI để xem trạng thái mới.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Dynamic Island

/// Một vùng của Dynamic Island. Widget đặt từng vùng vào đúng chỗ (`DynamicIslandExpandedRegion`,
/// `compactLeading`…), unit test xếp các vùng mở rộng lại gần giống để vẽ ảnh.
///
/// Là một `View` (không phải struct chứa các thuộc tính trả về view): tạo View ở đâu cũng được, còn
/// các modifier của SwiftUI (`.font`, `.frame`…) chỉ chạy trong `body`, trên main actor. Nhờ vậy không
/// phụ thuộc vào việc closure của `DynamicIsland` chạy trên actor nào.
public struct BuildActivityIslandRegion: View {
    public enum Region: Sendable {
        // Mở rộng (chạm giữ vào Dynamic Island)
        case leading, trailing, center, bottom
        // Thu gọn (app khác đang mở) và tối giản (có hai Live Activity cùng lúc)
        case compactLeading, compactTrailing, minimal
    }

    // Dùng init tự sinh (memberwise), không tự viết init: init tự viết của một View thuộc main actor,
    // còn init tự sinh thì không (mọi thuộc tính đều `Sendable`), gọi được từ mọi closure.
    public let region: Region
    public let attributes: BuildActivityAttributes
    public let state: BuildActivityAttributes.ContentState

    public init(region: Region, attributes: BuildActivityAttributes, state: BuildActivityAttributes.ContentState) {
        self.region = region
        self.attributes = attributes
        self.state = state
    }

    public var body: some View {
        switch region {
        case .leading: leading
        case .trailing: trailing
        case .center: center
        case .bottom: bottom
        case .compactLeading, .minimal: BuildActivityIcon(phase: state.phase)
        case .compactTrailing: compactTrailing
        }
    }

    /// Trái: icon và số lần chạy.
    private var leading: some View {
        Label {
            Text(verbatim: attributes.label)
        } icon: {
            BuildActivityIcon(phase: state.phase)
        }
        .font(.headline)
    }

    /// Phải: thời gian chạy.
    private var trailing: some View {
        BuildActivityElapsed(state: state)
            .font(.headline)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 80, alignment: .trailing)
    }

    /// Giữa: tên job.
    private var center: some View {
        Text(verbatim: attributes.jobName)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
    }

    /// Dưới: trạng thái và dòng log cuối.
    private var bottom: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.phase.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(state.phase.color)
            if let line = state.lastLine {
                Text(verbatim: line)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Thu gọn, bên phải. Đang chạy: thời gian chạy. Chưa chạy: số lần chạy ("#111").
    @ViewBuilder
    private var compactTrailing: some View {
        if state.startedAt == nil {
            Text(verbatim: attributes.label)
        } else {
            BuildActivityElapsed(state: state)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 44)
        }
    }
}

#Preview("Màn hình khoá") {
    BuildActivityLockScreenView(
        attributes: BuildActivityAttributes(jobID: "j-demo-111", runNumber: 111, jobName: "Build ứng dụng"),
        state: .init(phase: .running, lastLine: "Compiling NotesKit (iPhone)", startedAt: .now.addingTimeInterval(-95),
                     finishedAt: nil)
    )
    .padding()
}
#endif
