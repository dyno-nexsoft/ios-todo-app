import AppIntents
import CIModels

/// Nút "Đã xem" trên widget (Bài 27, widget tương tác từ iOS 17). Xem docs/bai-27-widget-tuong-tac.md.
///
/// File này biên dịch vào CẢ app lẫn widget extension (xem `sources` của CIAppWidget trong project.yml), như
/// tài liệu "Adding interactivity to widgets and Live Activities" của Apple yêu cầu với intent của nút
/// trong widget. Dù vậy iOS chạy `perform()` TRONG TIẾN TRÌNH CỦA WIDGET EXTENSION (mặc định, vì intent
/// không có `openAppWhenRun`), không mở app. Vì vậy nó chỉ làm được việc nhỏ, nhanh, không cần app:
/// - không gọi máy chủ (API key nằm trong Keychain của app, widget không đọc được);
/// - chỉ ghi id job lỗi vào App Group (`SeenFailureStore`, module CIModels, có unit test chạy trên Windows);
/// - ghi xong mới `return`: trả về rồi thì iOS hỏi lại timeline của widget (`getTimeline`), khung hình mới
///   đọc id vừa ghi.
///
/// Swift 6: `AppIntent` là `Sendable`. `@Parameter` là cách App Intents lưu tham số (iOS tự mã hoá nó
/// khi gắn intent vào nút, rồi giải mã lúc bấm), nên struct không cần biến thay đổi được nào khác.
struct MarkFailureSeenIntent: AppIntent {
    static var title: LocalizedStringResource { "Đánh dấu đã xem job lỗi" }
    static var description: IntentDescription {
        IntentDescription("Đánh dấu job lỗi trên widget là đã xem. Job lỗi mới sẽ lại hiện màu đỏ.")
    }

    /// Không hiện trong app Phím tắt: intent cần id job lỗi mà chỉ widget biết.
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Job")
    var jobID: String

    /// App Intents cần init không tham số (để tạo intent rồi điền tham số khi chạy).
    init() {}

    init(jobID: String) {
        self.jobID = jobID
    }

    func perform() async throws -> some IntentResult {
        SeenFailureStore.appGroup()?.markSeen(jobID)
        return .result()
    }
}
