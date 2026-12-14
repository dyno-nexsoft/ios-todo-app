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

    /// Màu của trạng thái, dùng cho cả icon và chữ.
    ///
    /// Dùng token đạt tương phản WCAG AA (xem Tokens.swift) cho cả icon: accessibility audit
    /// đo cả hình (icon xám `.secondary` hay xanh lá hệ thống trên nền trắng chỉ khoảng 2–3:1).
    var color: Color {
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
            .foregroundStyle(state.color)
            // Icon "đang chạy" nhấp nháy nhẹ. Người dùng bật "Giảm chuyển động" thì đứng yên.
            // (Tắt khi chạy UI test: ảnh chụp không bị bắt đúng lúc icon đang mờ.)
            .symbolEffect(.pulse, options: .repeating,
                          isActive: state == .running && !reduceMotion && !AppEnvironment.isUITesting)
            .accessibilityLabel(Text(state.title))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
}

// MARK: - Tên job dễ đọc

extension Job {
    /// Tên dễ đọc cho các action đã biết: "ci.build" → "Build ứng dụng".
    ///
    /// VoiceOver đọc "ci.build" thành "c i chấm build", và accessibility audit báo
    /// "Label not human-readable". Action lạ (máy chủ mới thêm) thì trả `nil`, hiển thị tên gốc.
    var displayName: LocalizedStringResource? {
        switch actionName {
        case "ci.build": "Build ứng dụng"
        case "ci.clean": "Dọn dẹp máy build"
        case "ci.gen": "Sinh tài liệu API"
        case "ci.upload": "Tải bản build lên"
        case "ci.replace": "Thay SDK"
        case "ci.reposts": "Đăng lại video"
        case "ci.interaction": "Tương tác bài viết"
        case "ai.fix": "AI sửa lỗi"
        default: nil
        }
    }

    /// Tiêu đề để hiển thị: tên dễ đọc nếu có, không thì tên action gốc.
    var titleText: Text {
        if let displayName {
            Text(displayName)
        } else {
            Text(verbatim: title)
        }
    }
}

/// Cách đọc một mã kỹ thuật cho VoiceOver: "linh.pham" → "linh pham", "builder-2" → "builder 2".
func spokenIdentifier(_ text: String) -> String {
    text.map { ".-_".contains($0) ? " " : String($0) }.joined()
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
                    job.titleText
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

                // MỘT Text duy nhất thay vì nhiều Text rời trong HStack:
                // chữ lớn thì xuống dòng tự nhiên (không vỡ thành nhiều cột), và dấu "·"
                // không bị audit đo riêng như một phần tử quá nhỏ.
                Text(verbatim: metadata)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
        .padding(.vertical, Spacing.xxs)
        // VoiceOver đọc cả dòng một lần: "Lỗi, ci.build, #107, …"
        .accessibilityElement(children: .combine)
    }

    /// "an.nguyen · 25 phút trước · 5 phút, 34 giây"
    private var metadata: String {
        var parts: [String] = []
        if let createdBy = job.createdBy {
            parts.append(createdBy)
        }
        if let createdAt = job.createdAt {
            // .relative: "25 phút trước" / "25 minutes ago", theo ngôn ngữ và vùng của máy
            parts.append(createdAt.formatted(.relative(presentation: .named)))
        }
        if let duration = job.duration() {
            parts.append(JobFormat.duration(duration))
        }
        return parts.joined(separator: " · ")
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
                    .foregroundStyle(Color.warningText)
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
