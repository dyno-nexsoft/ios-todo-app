import AppIntents
import CIFeatures
import CIModels
import CINetworking
import CIShared
import Foundation

// App Intents: các "việc" app cho Siri, Shortcuts và Spotlight gọi mà không cần mở giao diện.
//
// Mỗi intent là một struct có `title` và hàm `perform()`. Xcode đọc các struct này lúc build
// (bước "Extract App Intents metadata") nên chúng xuất hiện trong app Phím tắt ngay khi cài app,
// không cần đăng ký gì thêm. Nằm trong target app (AppIntents chỉ có trên nền tảng Apple, và Xcode
// chỉ đọc intent trong target app); logic thuần nằm ở IntentLogic.swift (module CIFeatures).
//
// Swift 6: `AppIntent` là `Sendable`, nên struct intent không giữ trạng thái gì thay đổi được.
// `perform()` chạy trên MainActor vì cần đọc `ServerStore` và mở màn hình qua `AppRouter`.
// Các thuộc tính `static` viết dạng computed (`{ ... }`) như ví dụ trong tài liệu của Apple:
// không có biến toàn cục nào để Swift 6 phải kiểm tra an toàn đa luồng.

/// Bản tóm tắt job cho intent: chế độ demo thì hỏi thẳng máy chủ giả lập, không thì đọc bản app
/// đã ghi vào App Group (intent không gọi máy chủ thật, giống widget).
@MainActor
enum IntentJobSummary {
    static func current() async -> JobSummary? {
        if ServerStore.savedConnectionIsDemo() {
            let page = try? await DemoCIServer.shared.jobs(state: nil, before: nil, limit: AppConfig.jobPageSize)
            return page.map { JobSummary(jobs: $0.jobs, now: .now) }
        }
        return JobSummaryStore.appGroup()?.load()
    }
}

/// "Mở job lỗi gần nhất": mở app tới chi tiết job lỗi mới nhất (không có thì mở tab Job).
struct OpenLatestFailedJobIntent: AppIntent {
    static var title: LocalizedStringResource { "Mở job lỗi gần nhất" }
    static var description: IntentDescription { IntentDescription("Mở app CI tới chi tiết job lỗi gần nhất.") }
    /// Chạy xong thì đưa app lên màn hình (intent này để mở app).
    static var openAppWhenRun: Bool { true }

    @MainActor
    func perform() async throws -> some IntentResult {
        let summary = await IntentJobSummary.current()
        IntentNavigator.open(JobSummary.link(for: summary))
        return .result()
    }
}

/// "Xem số job đang chạy": trả lời bằng một câu, không mở app.
struct RunningJobsIntent: AppIntent {
    static var title: LocalizedStringResource { "Xem số job đang chạy" }
    static var description: IntentDescription { IntentDescription("Cho biết có bao nhiêu job đang chạy và đang chờ.") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let summary = await IntentJobSummary.current()
        let answer = JobSummaryAnswer.running(summary)
        // `answer` đã được dịch theo ngôn ngữ của app (IntentLogic.swift)
        return .result(dialog: "\(answer)")
    }
}

/// App Shortcuts: câu lệnh có sẵn ngay khi cài app, người dùng không phải tự tạo phím tắt.
///
/// Mỗi câu phải chứa tên app (`\(.applicationName)`) đúng một lần. Siri chưa hỗ trợ tiếng Việt,
/// nên mỗi intent có cả câu tiếng Việt (app Phím tắt, Spotlight) lẫn câu tiếng Anh (Siri).
/// Xem docs/bai-11-widget-va-app-intents.md.
struct CIAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenLatestFailedJobIntent(),
            phrases: [
                "Mở job lỗi gần nhất trong \(.applicationName)",
                "Open the latest failed job in \(.applicationName)",
            ],
            shortTitle: "Job lỗi gần nhất",
            systemImageName: "xmark.octagon"
        )
        AppShortcut(
            intent: RunningJobsIntent(),
            phrases: [
                "Có bao nhiêu job đang chạy trong \(.applicationName)",
                "How many jobs are running in \(.applicationName)",
            ],
            shortTitle: "Job đang chạy",
            systemImageName: "arrow.triangle.2.circlepath"
        )
    }
}
