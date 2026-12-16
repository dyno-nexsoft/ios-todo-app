import CIFeatures
import CIModels
import CINetworking
import CIShared
import SwiftUI
import UIKit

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
            .foregroundStyle(JobRowStyle.style(state.color, prominence: backgroundProminence))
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
    @Environment(\.backgroundProminence) private var backgroundProminence
    private var motion: MotionLevel { .current(reduceMotion: reduceMotion) }
}

/// Màu chữ và icon trong dòng job, kể cả khi dòng đang được chọn.
///
/// Cột danh sách của split view (iPad, iPhone Duo mở ra) tô dòng đang chọn bằng nền màu nhấn đặc. SwiftUI báo điều
/// đó qua `backgroundProminence == .increased`: chữ màu mặc định tự thành trắng, nhưng màu tự đặt (`.dangerText`,
/// `.secondaryText`) thì không, chữ đỏ và xám trên nền xanh gần như không đọc được. Khi đó dùng màu phân cấp của hệ
/// thống (`.primary`, `.secondary`), như dòng được chọn trong Mail.
enum JobRowStyle {
    static func style(_ color: Color, prominence: BackgroundProminence, secondary: Bool = false) -> AnyShapeStyle {
        guard prominence == .increased else { return AnyShapeStyle(color) }
        return secondary ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary)
    }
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
    /// Ngôn ngữ và vùng của View (Bài 28): thường là của máy, Preview/test có thể đặt khác.
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// `.increased` khi dòng đang được chọn trong cột danh sách (nền màu nhấn), xem `JobRowStyle`.
    @Environment(\.backgroundProminence) private var backgroundProminence

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            JobStateIcon(state: job.state)

            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if dynamicTypeSize.isAccessibilitySize {
                    // Cỡ chữ trợ năng: số lần chạy xuống dòng riêng. Để cùng hàng thì "#108" chiếm cả một cột
                    // bên phải, tên job còn quá hẹp và bị bẻ từng chữ cái ("Buil / d / ứng / dụn / g").
                    job.titleText
                        .font(.headline)
                    runNumberText
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        job.titleText
                            .font(.headline)
                        Spacer()
                        runNumberText
                    }
                }

                if let detail = job.failure ?? job.lastLine {
                    Text(verbatim: JobFormat.withoutLeadingSymbol(detail))
                        .font(.subheadline)
                        .foregroundStyle(JobRowStyle.style(job.state == .failed ? Color.dangerText : Color.primary,
                                                           prominence: backgroundProminence))
                }

                // MỘT Text duy nhất thay vì nhiều Text rời trong HStack:
                // chữ lớn thì xuống dòng tự nhiên (không vỡ thành nhiều cột), và dấu "·"
                // không bị audit đo riêng như một phần tử quá nhỏ.
                Group {
                    if job.state == .running, job.startedAt != nil {
                        // Job đang chạy: thời gian chạy tính theo giờ hiện tại, mà dòng chỉ vẽ lại khi dữ liệu
                        // job đổi. Thử với máy chủ thật: build chạy nhiều phút cùng một dòng log thì số giây
                        // đứng yên. TimelineView vẽ lại mỗi giây, chỉ cho job đang chạy.
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: metadata(now: context.date))
                        }
                    } else {
                        // "3 phút trước" phải tự thành "4 phút trước" khi để app mở (Bài 33). Job dưới một
                        // phút tuổi ghi theo giây nên vẽ lại mỗi giây; còn lại mỗi phút là đủ.
                        // Dùng `Date.now` chứ không `context.date`: `context.date` là MỐC của lịch (với lịch
                        // mỗi phút là đầu phút), có thể sớm hơn giờ thật tới 59 giây, và job vừa tạo
                        // thành "sau 17 giây nữa".
                        TimelineView(.periodic(from: .now, by: isRecent ? 1 : 60)) { _ in
                            Text(verbatim: metadata(now: .now))
                        }
                    }
                }
                .font(.footnote)
                .foregroundStyle(JobRowStyle.style(Color.secondaryText, prominence: backgroundProminence, secondary: true))
            }
        }
        .padding(.vertical, Spacing.xxs)
        // VoiceOver đọc cả dòng một lần: "Lỗi, Chạy test, #107, …"
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var runNumberText: some View {
        if let runNumber = job.runNumber {
            Text(verbatim: "#\(runNumber)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(JobRowStyle.style(Color.secondaryText, prominence: backgroundProminence, secondary: true))
        }
    }

    /// Job tạo chưa tới một phút: thời gian tương đối còn ghi theo giây.
    private var isRecent: Bool {
        guard let createdAt = job.createdAt else { return false }
        return Date.now.timeIntervalSince(createdAt) < 60
    }

    /// "taylor · 25 phút trước · 5 phút, 34 giây"
    private func metadata(now: Date) -> String {
        var parts: [String] = []
        if let createdBy = job.createdBy {
            parts.append(createdBy)
        }
        if let createdAt = job.createdAt {
            // "25 phút trước" / "25 minutes ago", theo ngôn ngữ và vùng của View
            parts.append(LocaleFormat.relative(createdAt, now: now, locale: locale))
        }
        if let duration = job.duration(now: now) {
            parts.append(JobFormat.duration(duration, locale: locale))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Menu nhấn giữ

/// Menu khi nhấn giữ một dòng job (tab Job, tab Máy chủ), như nhấn giữ một thư trong Mail: chia sẻ hoặc sao
/// chép link `ciapp://job/<mã>`. Link chỉ có mã job, không có địa chỉ máy chủ hay API key (như nút chia sẻ ở
/// màn chi tiết).
struct JobContextMenu: View {
    let job: Job

    var body: some View {
        let url = DeepLink.job(id: job.id).url
        ShareLink(item: url) {
            Label("Chia sẻ link job", systemImage: "square.and.arrow.up")
        }
        Button("Sao chép link job", systemImage: "link") {
            UIPasteboard.general.url = url
        }
    }
}

// MARK: - Thông báo lỗi

/// Dòng báo đang xem dữ liệu đã lưu vì không tải được bản mới (mất mạng…), thay cho `ErrorRow` (Bài 15).
struct OfflineBanner: View {
    let savedAt: Date
    /// Lỗi khi tải bản mới, để người dùng biết vì sao.
    let message: String
    var retry: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Label {
                    // "14:05" nếu lưu trong hôm nay, có cả ngày tháng nếu từ hôm trước (LocaleFormat.savedTime)
                    Text("Đang xem dữ liệu lưu lúc \(LocaleFormat.savedTime(savedAt, now: .now, locale: locale))")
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

// MARK: - Vuốt dòng

/// Nút hiện ra khi vuốt một dòng job (Bài 33), cùng quy tắc với menu "…" của màn chi tiết (`JobDetailViewModel`).
/// "Huỷ" không dùng `role: .destructive`: trong List, vai trò đó khiến SwiftUI trượt dòng ra khỏi danh sách như khi
/// xoá thư, trong khi job huỷ xong vẫn còn đó. Màu đỏ đặt bằng `tint`.
struct JobSwipeActions: View {
    let job: Job
    let cancel: () -> Void
    let retry: () -> Void

    var body: some View {
        if JobDetailViewModel.canCancel(job) {
            Button("Huỷ", systemImage: "stop.circle", action: cancel)
                .tint(.red)
        }
        if JobDetailViewModel.canRetry(job) {
            Button("Chạy lại", systemImage: "arrow.clockwise", action: retry)
                .tint(.blue)
        }
    }
}

// MARK: - Đang lọc

/// Dòng "Đang lọc: Lỗi" ở đầu danh sách, có nút bỏ lọc (Bài 33).
struct ActiveFilterRow: View {
    let state: JobState
    let clear: () -> Void

    var body: some View {
        // Chữ lớn (cỡ trợ năng) thì nút xuống dòng dưới, không bóp chữ còn một cột hẹp
        ViewThatFits(in: .horizontal) {
            HStack {
                label
                Spacer()
                clearButton
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                label
                clearButton
            }
        }
        .font(.subheadline)
    }

    private var label: some View {
        Label {
            Text("Đang lọc: \(Text(state.title))")
        } icon: {
            Image(systemName: state.systemImage)
        }
        .foregroundStyle(Color.secondaryText)
        // Gắn vào chữ, không gắn vào cả dòng: identifier đặt ở khung ngoài đè lên identifier của nút bên trong
        .accessibilityIdentifier(AccessibilityID.activeFilterRow)
    }

    private var clearButton: some View {
        // `.borderless`: chỉ chữ là nút, chạm vào phần còn lại của dòng không bỏ lọc
        Button("Bỏ lọc", action: clear)
            .buttonStyle(.borderless)
            .accessibilityIdentifier(AccessibilityID.clearFilterButton)
    }
}
