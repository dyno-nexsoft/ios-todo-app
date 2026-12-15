import CIShared
import Foundation

/// Bản giả của `LogSummarizing` (Bài 24): không dùng mô hình, trả về kết quả cố định theo từng bước
/// như stream thật.
///
/// Dùng cho:
/// - UI test (`LaunchArgument.fakeAISummary`): Simulator trên máy ảo của GitHub Actions không có
///   Apple Intelligence, mô hình thật báo không khả dụng, nên chỉ bản giả chụp được màn kết quả;
/// - Xcode Preview và unit test (chạy cả trên Windows).
public struct FakeLogSummarizer: LogSummarizing {
    public var availability: LogSummaryAvailability = .available
    /// Ngôn ngữ "mô hình" giả viết được.
    var supportedLanguages: Set<ResponseLanguage> = Set(ResponseLanguage.allCases)
    /// Chờ giữa hai bước của stream (UI test để thấy kết quả hiện dần; unit test để 0).
    public var stepDelay: Duration = .zero
    /// Ném lỗi này thay vì trả kết quả.
    public var error: LogSummaryError?
    /// Giả lập context window: prompt dài hơn chừng này ký tự thì ném `contextTooLong`.
    var maxPromptCharacters: Int?

    public init(availability: LogSummaryAvailability = .available,
                supportedLanguages: Set<ResponseLanguage> = Set(ResponseLanguage.allCases),
                stepDelay: Duration = .zero,
                error: LogSummaryError? = nil,
                maxPromptCharacters: Int? = nil) {
        self.availability = availability
        self.supportedLanguages = supportedLanguages
        self.stepDelay = stepDelay
        self.error = error
        self.maxPromptCharacters = maxPromptCharacters
    }

    /// Bản giả cho từng chế độ của UI test.
    public init(mode: FakeAISummary) {
        switch mode {
        case .ready:
            self.init(stepDelay: .milliseconds(250))
        case .notEnabled:
            self.init(availability: .unavailable(.appleIntelligenceNotEnabled))
        case .notEligible:
            self.init(availability: .unavailable(.deviceNotEligible))
        case .modelNotReady:
            self.init(availability: .unavailable(.modelNotReady))
        }
    }

    public func supports(_ language: ResponseLanguage) -> Bool {
        supportedLanguages.contains(language)
    }

    public func summarize(_ request: LogSummaryRequest) -> AsyncThrowingStream<LogDiagnosisDraft, any Error> {
        // Đọc hết thuộc tính ra hằng trước: Task bên dưới chỉ giữ giá trị Sendable
        let failure = availability == .available ? self.error : .unavailable
        let tooLong = maxPromptCharacters.map { request.prompt.count > $0 } ?? false
        let steps = Self.steps(of: Self.sample(for: request))
        let delay = stepDelay

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if let failure { throw failure }
                    if tooLong { throw LogSummaryError.contextTooLong }
                    for step in steps {
                        if delay > .zero { try await Task.sleep(for: delay) }
                        try Task.checkCancellation()
                        continuation.yield(step)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Các bản của kết quả theo thứ tự sinh: mỗi bước thêm một trường, như mô hình thật.
    static func steps(of result: LogDiagnosisDraft) -> [LogDiagnosisDraft] {
        var draft = LogDiagnosisDraft()
        var steps: [LogDiagnosisDraft] = []
        draft.summary = result.summary
        steps.append(draft)
        draft.failedStep = result.failedStep
        steps.append(draft)
        draft.likelyCause = result.likelyCause
        steps.append(draft)
        for suggestion in result.suggestions {
            draft.suggestions.append(suggestion)
            steps.append(draft)
        }
        return steps
    }

    /// Kết quả cố định, viết theo log của job mẫu #107 (`DemoCIServer`: 2 test lỗi). Ngôn ngữ theo
    /// câu "You MUST respond in …" trong instructions, như mô hình thật.
    public static func sample(for request: LogSummaryRequest) -> LogDiagnosisDraft {
        let english = request.instructions.contains("respond in \(ResponseLanguage.english.englishName)")
        return english ? sampleEnglish : sampleVietnamese
    }

    static let sampleVietnamese = LogDiagnosisDraft(
        summary: "Phân tích code đều qua, job dừng ở bước test với mã thoát 65 vì 2 trong 214 test thất bại.",
        failedStep: "Chạy test trên iPhone Simulator",
        likelyCause: "Hai test thất bại: testMergeKeepsNewest nhận 2 bản ghi thay vì 3, và testDeleteRemovesAttachments không xoá tệp đính kèm.",
        suggestions: [
            "Xem lại logic gộp dữ liệu trong SyncService: bản mới nhất phải được giữ lại.",
            "Kiểm tra NoteStore có xoá tệp đính kèm khi xoá ghi chú không.",
            "Chạy lại hai test này trên máy, sửa xong thì push và chạy lại job.",
        ]
    )

    static let sampleEnglish = LogDiagnosisDraft(
        summary: "Code analysis passed; the job stopped at the test step with exit code 65 because 2 of 214 tests failed.",
        failedStep: "Running tests on the iPhone simulator",
        likelyCause: "Two tests failed: testMergeKeepsNewest got 2 records instead of 3, and testDeleteRemovesAttachments did not delete the attachments.",
        suggestions: [
            "Review the merge logic in SyncService: the newest record must be kept.",
            "Check that NoteStore deletes attachments when a note is deleted.",
            "Run these two tests locally, then push the fix and run the job again.",
        ]
    )
}

/// Máy chạy iOS cũ hơn 26: chưa có Foundation Models, mục AI bị ẩn.
public struct UnsupportedLogSummarizer: LogSummarizing {
    public init() {}
    public var availability: LogSummaryAvailability { .unavailable(.osTooOld) }

    public func supports(_ language: ResponseLanguage) -> Bool { false }

    public func summarize(_ request: LogSummaryRequest) -> AsyncThrowingStream<LogDiagnosisDraft, any Error> {
        AsyncThrowingStream { $0.finish(throwing: LogSummaryError.unavailable) }
    }
}
