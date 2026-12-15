import CIFeatures
import CIModels
import CINetworking
import CIShared
import SwiftUI

/// Mục "Tóm tắt bằng AI" trên màn chi tiết job lỗi (Bài 24).
///
/// Chỉ import SwiftUI, không import FoundationModels: phần dùng mô hình nằm sau protocol
/// `LogSummarizing`, nên file này không gặp tên trùng giữa hai framework.
///
/// Tuỳ trạng thái của mô hình trên máy:
/// - dùng được: nút "Tóm tắt lỗi bằng AI", rồi kết quả hiện dần từng phần (stream);
/// - chưa bật Apple Intelligence, mô hình chưa tải xong: lời giải thích thay cho nút;
/// - máy không hỗ trợ, iOS cũ hơn 26: ẩn cả mục (xem `LogSummaryAvailability.showsSection`).
struct AISummarySection: View {
    let model: LogSummaryViewModel
    let job: Job

    var body: some View {
        if model.availability.showsSection {
            Section {
                content
            } header: {
                SectionHeader("Tóm tắt bằng AI")
            } footer: {
                SectionHeader("Mô hình AI chạy ngay trên máy này, log không được gửi đi đâu. AI có thể sai, hãy đối chiếu với log.", isFooter: true)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.availability {
        case .available:
            phaseContent
        case .unavailable(.appleIntelligenceNotEnabled):
            unavailableRow("Bật Apple Intelligence trong Cài đặt để tóm tắt lỗi bằng AI ngay trên máy.",
                           systemImage: "sparkles")
        case .unavailable(.modelNotReady):
            unavailableRow("Mô hình AI đang được tải về máy. Mở lại màn hình này sau ít phút.",
                           systemImage: "arrow.down.circle")
        case .unavailable:
            EmptyView()
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch model.phase {
        case .idle:
            Button {
                model.start(job: job)
            } label: {
                Label("Tóm tắt lỗi bằng AI", systemImage: "sparkles")
            }
            .accessibilityIdentifier(AccessibilityID.aiSummaryButton)
        case .readingLog:
            progressRow("Đang đọc log…")
        case .generating(let draft):
            // Dòng trạng thái ở trên, kết quả hiện dần bên dưới
            progressRow("Đang tóm tắt…")
            DiagnosisRows(draft: draft)
        case .finished(let draft):
            DiagnosisRows(draft: draft)
            notes
            Button {
                model.start(job: job)
            } label: {
                Label("Tóm tắt lại", systemImage: "arrow.clockwise")
            }
            .accessibilityIdentifier(AccessibilityID.aiSummaryAgainButton)
        case .failed(let failure):
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Label {
                    failureText(failure)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.warningText)
                }
                if failure != .emptyLog {
                    Button("Thử lại") {
                        model.start(job: job)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    /// Ghi chú dưới kết quả: chỉ đọc phần cuối của log, phải trả lời bằng tiếng Anh.
    @ViewBuilder
    private var notes: some View {
        if let excerpt = model.excerpt, excerpt.isTrimmed {
            Text("Dựa trên \(excerpt.includedLines) dòng cuối của log.")
                .font(.footnote)
                .foregroundStyle(Color.secondaryText)
        }
        if model.usesFallbackLanguage {
            Text("Mô hình AI trên máy này chưa hỗ trợ tiếng Việt nên trả lời bằng tiếng Anh.")
                .font(.footnote)
                .foregroundStyle(Color.secondaryText)
        }
    }

    private func unavailableRow(_ text: LocalizedStringKey, systemImage: String) -> some View {
        Label {
            Text(text)
                .foregroundStyle(Color.secondaryText)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Color.secondaryText)
                .accessibilityHidden(true)   // trang trí; VoiceOver đọc câu giải thích là đủ
        }
        // Gộp thành MỘT phần tử mang identifier. Không gộp thì identifier gắn vào cả biểu tượng lẫn chữ,
        // UI test lấy nhầm biểu tượng "sparkles" (nhãn "Tia Lửa") thay cho câu giải thích.
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.aiSummaryUnavailable)
    }

    private func progressRow(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: Spacing.sm) {
            ProgressView()
            Text(text)
                .foregroundStyle(Color.secondaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.aiSummaryProgress)
    }

    private func failureText(_ failure: LogSummaryViewModel.Failure) -> Text {
        switch failure {
        case .unavailable:
            Text("Mô hình AI trên máy hiện không dùng được.")
        case .contextTooLong:
            Text("Log quá dài so với mô hình AI trên máy, kể cả khi chỉ đọc phần cuối.")
        case .guardrail:
            Text("Bộ lọc an toàn của Apple đã chặn câu trả lời cho log này.")
        case .unsupportedLanguage:
            Text("Mô hình AI trên máy chưa hỗ trợ ngôn ngữ của log hoặc của app.")
        case .busy:
            Text("Mô hình AI đang bận. Thử lại sau giây lát.")
        case .emptyLog:
            Text("Log trống, không có gì để tóm tắt.")
        case .couldNotReadLog(let message):
            Text("Không đọc được log: \(message)")
        case .emptyResult:
            Text("Mô hình AI không trả lời.")
        case .other(let message):
            Text("Không tóm tắt được: \(message)")
        }
    }
}

/// Các trường của kết quả, theo thứ tự mô hình sinh ra. Trường chưa sinh tới (đang stream) thì chưa hiện.
private struct DiagnosisRows: View {
    let draft: LogDiagnosisDraft

    var body: some View {
        if let summary = text(draft.summary) {
            field("Tóm tắt", value: summary)
                .accessibilityIdentifier(AccessibilityID.aiSummaryResult)
        }
        if let failedStep = text(draft.failedStep) {
            field("Bước lỗi", value: failedStep)
        }
        if let likelyCause = text(draft.likelyCause) {
            field("Nguyên nhân có thể", value: likelyCause)
        }
        if !draft.suggestions.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                fieldTitle("Gợi ý sửa")
                // Danh sách chỉ thêm vào cuối khi stream, nên dùng vị trí làm id được
                ForEach(Array(draft.suggestions.enumerated()), id: \.offset) { _, suggestion in
                    Label {
                        Text(verbatim: suggestion)
                    } icon: {
                        Image(systemName: "lightbulb")
                            .foregroundStyle(.tint)
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Chữ mô hình trả về (bỏ khoảng trắng thừa), `nil` nếu chưa có.
    private func text(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func field(_ title: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            fieldTitle(title)
            // Chữ do mô hình sinh ra: dữ liệu, không dịch
            Text(verbatim: value)
        }
        .accessibilityElement(children: .combine)
    }

    private func fieldTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.secondaryText)
    }
}

#Preview {
    let job = DemoCIServer.sampleJobs(now: .now)[2]
    NavigationStack {
        List {
            AISummarySection(
                model: LogSummaryViewModel(api: DemoCIServer.shared, jobID: job.id,
                                           summarizer: FakeLogSummarizer(stepDelay: .milliseconds(400))),
                job: job
            )
        }
    }
}
