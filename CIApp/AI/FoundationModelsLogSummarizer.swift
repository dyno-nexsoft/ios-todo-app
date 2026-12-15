import CIFeatures
import Foundation
import FoundationModels

// Bài 24: bản thật của `LogSummarizing`, dùng mô hình ngôn ngữ chạy trên máy của Apple
// (framework Foundation Models, iOS 26). Giải thích: docs/bai-24-ai-tren-may.md
//
// - Chỉ có trên nền tảng Apple: file nằm trong target app, không thuộc package CIKit, nên `swift test`
//   trên Windows không biên dịch nó.
// - App vẫn hỗ trợ iOS 17, nên mọi thứ ở đây có `@available(iOS 26, *)`; AppEnvironment chỉ tạo
//   bản này sau `if #available(iOS 26, *)`. project.yml liên kết framework dạng weak để app vẫn mở
//   được trên iOS 17–18 (máy không có FoundationModels.framework).
// - File KHÔNG import SwiftUI: FoundationModels có những tên rất chung (`Prompt`, `Instructions`,
//   `Transcript`, `Tool`…), để riêng thì không lo trùng tên với SwiftUI.
// - Log không rời khỏi máy: mô hình chạy trên chính iPhone/iPad, không gọi mạng.

/// Dữ liệu có cấu trúc mô hình phải sinh ra (guided generation).
///
/// `@Generable` cho framework biết "khuôn" của câu trả lời: mô hình chỉ được sinh đúng các trường này,
/// không phải tự đọc JSON hay đoán định dạng. `@Guide` mô tả từng trường cho mô hình (viết bằng
/// tiếng Anh như Apple khuyên; tên thuộc tính cũng là một phần của "câu hỏi"). Mô hình sinh các
/// trường THEO THỨ TỰ KHAI BÁO, nên khi stream, tóm tắt hiện trước, gợi ý sửa hiện sau cùng.
@available(iOS 26, *)
@Generable(description: "A diagnosis of a failed CI job, based on the end of its log")
struct LogDiagnosis {
    @Guide(description: "A short summary of what happened in the job, in one or two sentences")
    var summary: String

    @Guide(description: "The step that failed, such as a test suite, a build phase or a command. A few words.")
    var failedStep: String

    @Guide(description: "The most likely cause of the failure, in one or two sentences, using only facts from the log")
    var likelyCause: String

    @Guide(description: "Concrete actions that a developer can take to fix the failure", .maximumCount(3))
    var suggestions: [String]
}

@available(iOS 26, *)
extension LogDiagnosisDraft {
    /// Một bản (đang sinh dở) của kết quả khi stream: trường chưa sinh tới là `nil`. Mảng đang sinh
    /// có kiểu `[String].PartiallyGenerated` (mảng các phần tử đang sinh); `Array(…)` đổi về `[String]`.
    init(_ partial: LogDiagnosis.PartiallyGenerated) {
        self.init(summary: partial.summary, failedStep: partial.failedStep, likelyCause: partial.likelyCause,
                  suggestions: partial.suggestions.map { Array($0) } ?? [])
    }
}

/// Tóm tắt log bằng `SystemLanguageModel` (mô hình nền tảng chạy trên máy).
///
/// `SystemLanguageModel` và `LanguageModelSession` đều là `Sendable` (theo tài liệu của Apple), nên
/// struct này cũng `Sendable`, dùng được từ ViewModel `@MainActor` mà không cần actor riêng.
@available(iOS 26, *)
struct FoundationModelsLogSummarizer: LogSummarizing {
    private var model: SystemLanguageModel { .default }

    var availability: LogSummaryAvailability {
        switch model.availability {
        case .available:
            .available
        case .unavailable(.deviceNotEligible):
            .unavailable(.deviceNotEligible)
        case .unavailable(.appleIntelligenceNotEnabled):
            .unavailable(.appleIntelligenceNotEnabled)
        case .unavailable(.modelNotReady):
            .unavailable(.modelNotReady)
        case .unavailable:
            // `UnavailableReason` không @frozen: bản iOS sau có thể thêm lý do mới
            .unavailable(.unknown)
        }
    }

    /// `supportsLocale` coi các vùng gần nhau là một (en_AU ≈ en_US), như tài liệu của Apple mô tả.
    func supports(_ language: ResponseLanguage) -> Bool {
        model.supportsLocale(Locale(identifier: language.localeIdentifier))
    }

    func summarize(_ request: LogSummaryRequest) -> AsyncThrowingStream<LogDiagnosisDraft, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // Mỗi lần tóm tắt một phiên mới: phiên giữ lịch sử hội thoại (transcript), mà
                    // lịch sử cũng chiếm chỗ trong context window.
                    let session = LanguageModelSession(instructions: request.instructions)
                    let stream = session.streamResponse(to: request.prompt, generating: LogDiagnosis.self)
                    for try await snapshot in stream {
                        continuation.yield(LogDiagnosisDraft(snapshot.content))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.translate(error))
                }
            }
            // Màn hình bỏ dở (ViewModel ngừng đọc stream): dừng sinh tiếp
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Đổi lỗi của framework sang `LogSummaryError` thuần (ViewModel và unit test không biết FoundationModels).
    static func translate(_ error: any Error) -> any Error {
        if error is CancellationError { return error }
        guard let error = error as? LanguageModelSession.GenerationError else {
            return LogSummaryError.failed(error.localizedDescription)
        }
        switch error {
        case .exceededContextWindowSize:
            return LogSummaryError.contextTooLong
        case .guardrailViolation, .refusal:
            return LogSummaryError.guardrail
        case .unsupportedLanguageOrLocale:
            return LogSummaryError.unsupportedLanguage
        case .assetsUnavailable:
            return LogSummaryError.unavailable
        case .rateLimited, .concurrentRequests:
            return LogSummaryError.busy
        default:
            // decodingFailure, unsupportedGuide và các lỗi bản iOS sau thêm vào
            return LogSummaryError.failed(error.localizedDescription)
        }
    }
}
