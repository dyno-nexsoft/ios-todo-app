import SwiftUI

// MARK: - Trạng thái job

extension JobState {
    /// Icon SF Symbols cho từng trạng thái.
    var systemImage: String {
        switch self {
        case .running: "arrow.triangle.2.circlepath.circle.fill"
        case .queued: "clock.fill"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .cancelled: "stop.circle.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }

    /// Màu icon (đồ hoạ, không cần đạt tương phản như chữ).
    var tint: Color {
        switch self {
        case .running: .brand
        case .queued, .cancelled, .unknown: .secondary
        case .succeeded: .success
        case .failed: .danger
        }
    }

    /// Màu CHỮ, đạt chuẩn tương phản WCAG AA (xem Tokens.swift).
    var textColor: Color {
        switch self {
        case .running: .brand
        case .queued, .cancelled, .unknown: .secondaryText
        case .succeeded: .successText
        case .failed: .dangerText
        }
    }
}

/// Icon trạng thái. Có nhãn cho VoiceOver, vì icon không có chữ.
struct JobStateIcon: View {
    let state: JobState

    var body: some View {
        Image(systemName: state.systemImage)
            .font(.title2)
            .foregroundStyle(state.tint)
            // Icon "đang chạy" nhấp nháy nhẹ. Người dùng bật "Giảm chuyển động" thì đứng yên.
            // (Tắt khi chạy UI test: ảnh chụp không bị bắt đúng lúc icon đang mờ.)
            .symbolEffect(.pulse, options: .repeating,
                          isActive: state == .running && !reduceMotion && !AppEnvironment.isUITesting)
            .accessibilityLabel(Text(state.title))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
}

// MARK: - Định dạng

enum JobFormat {
    /// 334 giây → "5 phút, 34 giây" (tiếng Việt) / "5 min, 34 sec" (tiếng Anh).
    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(max(0, seconds.rounded()))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }
}

// MARK: - Dòng job

/// Một dòng trong danh sách job: icon trạng thái, tên action, dòng log cuối, ai tạo, bao lâu.
struct JobRow: View {
    let job: Job

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            JobStateIcon(state: job.state)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: job.title)   // verbatim: tên action là dữ liệu, không dịch
                        .font(.headline)
                    Spacer()
                    if let runNumber = job.runNumber {
                        Text(verbatim: "#\(runNumber)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Color.secondaryText)
                    }
                }

                if let detail = job.failure ?? job.lastLine {
                    Text(verbatim: detail)
                        .font(.subheadline)
                        .foregroundStyle(job.state == .failed ? Color.dangerText : Color.primary)
                }

                metadata
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
        .padding(.vertical, Spacing.xxs)
        // VoiceOver đọc cả dòng một lần: "Lỗi, ci.build, #107, …"
        .accessibilityElement(children: .combine)
    }

    /// "an.nguyen · 25 phút trước · 5 phút, 34 giây"
    private var metadata: some View {
        HStack(spacing: Spacing.xxs) {
            if let createdBy = job.createdBy {
                Text(verbatim: createdBy)
                Text(verbatim: "·")
            }
            if let createdAt = job.createdAt {
                // .relative: "25 phút trước", tự dịch theo ngôn ngữ của app
                Text(createdAt, format: .relative(presentation: .named))
            }
            if let duration = job.duration() {
                Text(verbatim: "·")
                Text(verbatim: JobFormat.duration(duration))
            }
        }
    }
}

// MARK: - Thông báo lỗi

/// Dòng báo lỗi dùng chung (mất mạng, sai API key…), có nút thử lại.
struct ErrorRow: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label {
                Text(verbatim: message)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.warning)
            }
            .foregroundStyle(Color.primary)

            if let retry {
                Button("Thử lại", action: retry)
                    .buttonStyle(.bordered)
            }
        }
        .accessibilityIdentifier("errorRow")
    }
}

#Preview {
    List {
        ForEach(DemoCIServer.sampleJobs(now: .now).prefix(5)) { job in
            JobRow(job: job)
        }
        ErrorRow(message: "Không kết nối được máy chủ.") {}
    }
}
