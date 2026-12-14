import CIFeatures
import CIModels
import CINetworking
import CIShared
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
            // Đổi trạng thái (đang chờ → đang chạy → xong): icon mới thay icon cũ bằng hiệu ứng symbol,
            // màu chuyển dần (Bài 19). Giảm chuyển động thì chỉ mờ chéo.
            .contentTransition(motion.symbolTransition)
            // Icon "đang chạy" nhấp nháy nhẹ. Người dùng bật "Giảm chuyển động" thì đứng yên.
            // (Tắt khi chạy UI test: ảnh chụp không bị bắt đúng lúc icon đang mờ.)
            .symbolEffect(.pulse, options: .repeating,
                          isActive: state == .running && !reduceMotion && !AppEnvironment.isUITesting)
            .animation(motion.change, value: state)
            .accessibilityLabel(Text(state.title))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: MotionLevel { .current(reduceMotion: reduceMotion) }
}

// MARK: - Tên job dễ đọc

extension Job {
    /// Tên dễ đọc theo động từ cuối của action: "xcode.build" → "Build ứng dụng".
    ///
    /// VoiceOver đọc "xcode.build" thành "x code chấm build", và accessibility audit báo
    /// "Label not human-readable". Chỉ xét phần sau dấu chấm cuối, nên không cần liệt kê từng
    /// action của máy chủ. Động từ lạ thì trả `nil`, hiển thị tên gốc.
    var displayName: LocalizedStringResource? {
        guard let verb = actionName?.split(separator: ".").last?.lowercased() else { return nil }
        return switch verb {
        case "build": "Build ứng dụng"
        case "test": "Chạy test"
        case "analyze": "Phân tích code"
        case "archive": "Đóng gói bản phát hành"
        case "testflight": "Gửi lên TestFlight"
        case "upload": "Tải bản build lên"
        case "clean": "Dọn dẹp máy build"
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

// `spokenIdentifier` và `JobFormat` nằm ở JobFormat.swift (không phụ thuộc SwiftUI,
// test được trên Windows/Linux).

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
                    Text(verbatim: JobFormat.withoutLeadingSymbol(detail))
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
        // VoiceOver đọc cả dòng một lần: "Lỗi, Chạy test, #107, …"
        .accessibilityElement(children: .combine)
    }

    /// "taylor · 25 phút trước · 5 phút, 34 giây"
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

/// Dòng báo đang xem dữ liệu đã lưu vì không tải được bản mới (mất mạng…), thay cho `ErrorRow` (Bài 15).
struct OfflineBanner: View {
    let savedAt: Date
    /// Lỗi khi tải bản mới, để người dùng biết vì sao.
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Label {
                    Text("Đang xem dữ liệu lưu lúc \(Self.savedTimeText(savedAt))")
                } icon: {
                    Image(systemName: "icloud.slash")
                        .foregroundStyle(Color.warningText)
                }
                .foregroundStyle(Color.primary)

                Text(verbatim: message)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
            // VoiceOver đọc một lần cả hai dòng; UI test tìm dòng báo theo identifier này
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.offlineBanner)

            if let retry {
                Button("Thử lại", action: retry)
                    .buttonStyle(.bordered)
            }
        }
    }

    /// "14:05" nếu lưu trong hôm nay, "12 thg 12, 2026 lúc 14:05" nếu từ hôm trước (theo ngôn ngữ của máy).
    static func savedTimeText(_ date: Date, now: Date = .now) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(date: .abbreviated, time: .shortened)
    }
}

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
        .accessibilityIdentifier(AccessibilityID.errorRow)
    }
}

#Preview {
    List {
        ForEach(DemoCIServer.sampleJobs(now: .now).prefix(5)) { job in
            JobRow(job: job)
        }
        ErrorRow(message: "Không kết nối được máy chủ.") {}
        OfflineBanner(savedAt: .now.addingTimeInterval(-600), message: "Không kết nối được máy chủ.") {}
    }
}
