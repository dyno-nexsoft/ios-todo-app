import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 11: bản tóm tắt job cho widget, kho App Group, logic của App Intents.
// Toàn logic thuần nên chạy được cả bằng `swift test` trên Windows.

/// Ghi lại các bản tóm tắt ViewModel gửi đi, thay cho WidgetSummaryPublisher.
@MainActor
private final class RecordingPublisher: JobSummaryPublishing {
    private(set) var published: [JobSummary] = []

    func publish(_ summary: JobSummary) {
        published.append(summary)
    }
}

@MainActor
struct JobsViewModelWidgetTests {
    @Test func publishesSummaryAfterLoading() async throws {
        let publisher = RecordingPublisher()
        let model = JobsViewModel(api: DemoCIServer(), summaryPublisher: publisher)

        await model.load()

        let summary = try #require(publisher.published.last)
        #expect(summary.running == 1)
        #expect(summary.latestFailure?.id == "j-demo-107")
    }

    /// Đang lọc (ví dụ chỉ job thành công) thì trang đầu không phải toàn cảnh: không gửi.
    @Test func doesNotPublishWhileFiltered() async {
        let publisher = RecordingPublisher()
        let model = JobsViewModel(api: DemoCIServer(), summaryPublisher: publisher)
        model.filter = .succeeded

        await model.load()

        #expect(publisher.published.isEmpty)
    }
}

@MainActor
@Suite(.serialized)
struct IntentNavigatorTests {
    @Test func opensImmediatelyWhenHandlerIsSet() {
        IntentNavigator.reset()
        var opened: [DeepLink] = []
        IntentNavigator.setHandler { opened.append($0) }

        IntentNavigator.open(.job(id: "j-demo-107"))

        #expect(opened == [.job(id: "j-demo-107")])
        IntentNavigator.reset()
    }

    /// Intent chạy trước khi app kịp đăng ký: link được giữ lại rồi mở khi có hàm.
    @Test func keepsLinkUntilHandlerIsSet() {
        IntentNavigator.reset()
        var opened: [DeepLink] = []

        IntentNavigator.open(.tab(.jobs))
        #expect(opened.isEmpty)
        IntentNavigator.setHandler { opened.append($0) }

        #expect(opened == [.tab(.jobs)])
        IntentNavigator.reset()
    }
}

/// Câu trả lời được dịch theo ngôn ngữ của máy (Simulator trên CI mặc định tiếng Anh), nên test
/// chỉ kiểm tra những gì không đổi theo ngôn ngữ: con số, và hai trường hợp ra hai câu khác nhau.
struct JobSummaryAnswerTests {
    @Test func mentionsRunningAndQueuedCounts() {
        let summary = JobSummary(running: 7, queued: 3, latestFailure: nil, updatedAt: .now)
        let answer = JobSummaryAnswer.running(summary)
        #expect(answer.contains("7"))
        #expect(answer.contains("3"))
    }

    @Test func explainsMissingData() {
        let empty = JobSummary(running: 0, queued: 0, latestFailure: nil, updatedAt: .now)
        let missing = JobSummaryAnswer.running(nil)
        #expect(!missing.isEmpty)
        #expect(missing != JobSummaryAnswer.running(empty))
    }
}
