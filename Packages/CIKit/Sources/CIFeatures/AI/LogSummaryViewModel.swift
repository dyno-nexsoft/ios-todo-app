import CIModels
import CINetworking
import Foundation
import Observation

/// ViewModel của mục "Tóm tắt bằng AI" trên màn chi tiết job lỗi (Bài 24).
///
/// Đọc log từ máy chủ, giữ phần cuối (`LogExcerpt`), dựng prompt (`LogSummaryPrompt`) rồi đưa cho
/// `LogSummarizing`. Kết quả về dần (stream) nên giao diện hiện từng trường ngay khi có.
/// Không biết gì về FoundationModels hay SwiftUI: unit test chạy cả trên Windows với bản giả.
@MainActor
@Observable
public final class LogSummaryViewModel {
    public enum Phase: Equatable, Sendable {
        case idle
        case readingLog
        /// Đang sinh: các trường hiện dần.
        case generating(LogDiagnosisDraft)
        case finished(LogDiagnosisDraft)
        case failed(Failure)
    }

    /// Lý do không tóm tắt được, để giao diện hiện câu dịch được.
    public enum Failure: Equatable, Sendable {
        case unavailable
        case contextTooLong
        case guardrail
        case unsupportedLanguage
        case busy
        /// Log trống, không có gì để tóm tắt.
        case emptyLog
        /// Không đọc được log từ máy chủ (kèm câu mô tả lỗi mạng).
        case couldNotReadLog(String)
        /// Mô hình không trả về gì.
        case emptyResult
        case other(String)
    }

    public private(set) var availability: LogSummaryAvailability
    public private(set) var phase: Phase = .idle
    /// Đoạn log đã đưa cho mô hình ở lần gần nhất (để ghi "dựa trên N dòng cuối").
    public private(set) var excerpt: LogExcerpt?
    /// Mô hình chưa hỗ trợ ngôn ngữ của app nên trả lời bằng tiếng Anh.
    public private(set) var usesFallbackLanguage = false

    private let api: any CIAPI
    private let jobID: String
    private let summarizer: any LogSummarizing
    private let appLanguage: ResponseLanguage
    private let budget: LogExcerpt.Budget

    /// Đọc log tối đa chừng này lần (mỗi lần máy chủ trả một đoạn), tránh lặp mãi nếu máy chủ lỗi.
    /// Máy chủ CI và `DemoCIServer` trả hết phần còn lại của log trong một lần, nên thường chỉ cần 2 lần.
    static let maxLogRequests = 200
    /// Chỉ giữ chừng này dòng cuối khi đọc log: đủ cho `LogExcerpt`, không tốn RAM với log rất dài.
    static let keptLogLines = 2_000

    public init(api: any CIAPI, jobID: String, summarizer: any LogSummarizing,
                appLanguage: ResponseLanguage = .appLanguage, budget: LogExcerpt.Budget = .standard) {
        self.api = api
        self.jobID = jobID
        self.summarizer = summarizer
        self.appLanguage = appLanguage
        self.budget = budget
        availability = summarizer.availability
    }

    /// Đang đọc log hoặc đang sinh câu trả lời.
    var isWorking: Bool {
        switch phase {
        case .readingLog, .generating: true
        case .idle, .finished, .failed: false
        }
    }

    /// Đọc lại trạng thái của mô hình (gọi khi màn hình hiện ra).
    public func refreshAvailability() {
        availability = summarizer.availability
    }

    /// Bấm nút. Đổi `phase` ngay (nút bị khoá từ lúc này, bấm hai lần không chạy hai lượt),
    /// rồi làm việc trong một Task. Rời màn hình thì Task vẫn chạy nốt: mô hình trên máy xong trong
    /// vài giây, quay lại màn hình (ví dụ sau khi xem log) vẫn thấy kết quả.
    public func start(job: Job) {
        guard !isWorking else { return }
        phase = .readingLog
        Task { await run(job: job) }
    }

    /// Đọc log rồi tóm tắt (unit test gọi thẳng hàm này và chờ xong).
    public func summarize(job: Job) async {
        guard !isWorking else { return }
        phase = .readingLog
        await run(job: job)
    }

    /// Vượt context window thì thử lại một lần với nửa đoạn log.
    private func run(job: Job) async {
        refreshAvailability()
        guard availability == .available else {
            phase = .failed(.unavailable)
            return
        }

        let log: String
        do {
            log = try await readLog()
        } catch {
            phase = Task.isCancelled ? .idle : .failed(.couldNotReadLog(describe(error)))
            return
        }

        let choice = ResponseLanguage.choose(for: appLanguage) { summarizer.supports($0) }
        usesFallbackLanguage = choice.isFallback
        let instructions = LogSummaryPrompt.instructions(language: choice.language)

        var currentBudget = budget
        while true {
            let excerpt = LogExcerpt.tail(of: log, budget: currentBudget)
            guard !excerpt.text.isEmpty else {
                phase = .failed(.emptyLog)
                return
            }
            self.excerpt = excerpt
            let request = LogSummaryRequest(
                instructions: instructions,
                prompt: LogSummaryPrompt.prompt(excerpt: excerpt, action: job.actionName, failure: job.failure)
            )
            do {
                try await generate(request)
                return
            } catch LogSummaryError.contextTooLong where currentBudget == budget {
                currentBudget = budget.halved   // lần đầu vượt context window: thử lại với nửa đoạn log
            } catch {
                phase = Self.phase(after: error)
                return
            }
        }
    }

    /// Nhận từng bản của kết quả từ stream, cập nhật `phase`.
    private func generate(_ request: LogSummaryRequest) async throws {
        var latest = LogDiagnosisDraft()
        phase = .generating(latest)
        for try await draft in summarizer.summarize(request) {
            latest = draft
            phase = .generating(draft)
        }
        try Task.checkCancellation()
        phase = latest.isEmpty ? .failed(.emptyResult) : .finished(latest)
    }

    /// Đọc log từ đầu tới hết, giữ `keptLogLines` dòng cuối.
    private func readLog() async throws -> String {
        var buffer = LogBuffer(maxLines: Self.keptLogLines)
        var offset = 0
        for _ in 0..<Self.maxLogRequests {
            try Task.checkCancellation()
            let chunk = try await api.log(id: jobID, offset: offset)
            buffer.append(chunk.data)
            // Hết log: máy chủ không trả thêm gì, hoặc vị trí đọc tiếp không tăng
            guard !chunk.data.isEmpty, chunk.nextOffset > offset else { break }
            offset = chunk.nextOffset
        }
        return buffer.text
    }

    private static func phase(after error: any Error) -> Phase {
        if error is CancellationError { return .idle }
        guard let error = error as? LogSummaryError else { return .failed(.other(describe(error))) }
        switch error {
        case .contextTooLong: return .failed(.contextTooLong)
        case .guardrail: return .failed(.guardrail)
        case .unsupportedLanguage: return .failed(.unsupportedLanguage)
        case .unavailable: return .failed(.unavailable)
        case .busy: return .failed(.busy)
        case .failed(let message): return .failed(.other(message))
        }
    }
}
