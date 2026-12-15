import BackgroundTasks
import CIFeatures
import CIShared
import Foundation
import os
import UIKit

/// Ghi lại đường đi của việc chạy nền vào unified log của iOS (xem bằng app Console trên Mac).
let backgroundLog = Logger(subsystem: AppIdentifiers.logSubsystem, category: "background")

/// Phần gọi iOS của việc làm mới nền (Bài 23): lên lịch bằng `BGTaskScheduler`, và chạy
/// `BackgroundRefresher` khi iOS đánh thức app (`.backgroundTask(.appRefresh(…))` trong CIApp.swift).
///
/// Trình tự:
/// 1. App vào nền (RootView thấy `scenePhase == .background`): `sceneEnteredBackground` xin iOS lần
///    làm mới tiếp theo, và hỏi máy chủ lần cuối để ghi "lần thấy" mới nhất.
/// 2. Ít nhất 15 phút sau, KHI NÀO iOS THẤY HỢP LÝ, iOS mở app ở chế độ nền (không hiện gì) và gọi
///    `handle`: lên lịch lần sau, hỏi máy chủ, báo job vừa xong, cập nhật widget.
///
/// `@MainActor`: `ServerStore` và widget dùng trên main thread. `BGTaskScheduler` và
/// `BGAppRefreshTaskRequest` chỉ dùng trong các hàm này, không chuyền sang luồng khác, nên không cần
/// biết chúng có `Sendable` hay không.
///
/// Nằm trong target app, không thuộc package CIKit (BackgroundTasks, UIKit chỉ có trên nền tảng Apple).
/// Logic so sánh, chọn job cần báo, tính giờ lên lịch nằm ở BackgroundRefresh.swift (module CIFeatures)
/// và có unit test.
@MainActor
enum AppRefresh {
    /// UI test (`LaunchArgument.backgroundRefresh`): vào nền rồi chờ chừng này mới giả lập iOS đánh
    /// thức app. Job mới của máy chủ giả lập (`-fast-demo-jobs`) chờ 4 giây rồi chạy 3 giây.
    static let simulatedWakeDelay: Duration = .seconds(10)

    /// Xin iOS chạy làm mới nền sớm nhất sau `BackgroundRefresh.minimumInterval`.
    ///
    /// Mỗi identifier chỉ giữ MỘT yêu cầu đang chờ: gửi lại thì yêu cầu mới thay yêu cầu cũ, nên gọi
    /// nhiều lần không sao. Simulator thường báo lỗi "unavailable" (không hỗ trợ chạy nền): chỉ ghi log.
    static func schedule(now: Date = .now) {
        let request = BGAppRefreshTaskRequest(identifier: BackgroundRefresh.taskIdentifier)
        request.earliestBeginDate = BackgroundRefresh.earliestBeginDate(after: now)
        do {
            try BGTaskScheduler.shared.submit(request)
            backgroundLog.notice("Đã lên lịch làm mới nền")
        } catch {
            backgroundLog.error("Không lên lịch được làm mới nền: \(String(describing: error), privacy: .public)")
        }
    }

    /// iOS đánh thức app để làm mới nền. Có khoảng 30 giây: hết giờ thì SwiftUI huỷ Task đang chạy
    /// (yêu cầu mạng dừng theo), và lần sau vẫn có lịch vì đã `schedule()` ngay từ đầu.
    static func handle(store: ServerStore) async {
        schedule()
        guard let refresher = refresher(for: store) else { return }
        backgroundLog.notice("Bắt đầu làm mới nền")
        let notified = await refresher.run()
        let result = notified.map { $0.isEmpty ? "không có job mới xong" : $0.map(\.id).joined(separator: ", ") } ?? "lỗi mạng"
        backgroundLog.notice("Làm mới nền xong, đã báo: \(result, privacy: .public)")
    }

    /// App vừa vào nền: lên lịch lần làm mới tới, và hỏi máy chủ lần cuối để ghi "lần thấy" mới nhất
    /// (job vừa bắt đầu build ngay trước khi rời app cũng được tính).
    ///
    /// Vào nền là iOS sắp tạm dừng app: `beginBackgroundTask` xin thêm ít thời gian cho xong việc.
    static func sceneEnteredBackground(store: ServerStore) {
        schedule()
        guard let refresher = refresher(for: store) else { return }
        let extraTime = ExtraBackgroundTime.begin(name: "ciapp.last-look")
        Task {
            await refresher.run()
            // UI test: không đợi được iOS (Simulator không tự chạy làm mới nền), nên tự gọi đúng hàm
            // iOS sẽ gọi, sau một lúc, trong lúc app vẫn ở nền. Xem docs/bai-23-chay-nen-va-spotlight.md.
            if AppEnvironment.simulatesBackgroundRefresh {
                try? await Task.sleep(for: simulatedWakeDelay)
                backgroundLog.notice("UI test: giả lập iOS đánh thức app")
                await handle(store: store)
            }
            extraTime.end()
        }
    }

    /// Chưa kết nối máy chủ thì không có gì để làm.
    private static func refresher(for store: ServerStore) -> BackgroundRefresher? {
        guard store.isConnected else { return nil }
        return BackgroundRefresher(
            api: store.api,
            notifier: JobNotifier(),
            summaryPublisher: WidgetSummaryPublisher(),
            seenJobs: .standard,
            // Cùng công tắc "Báo khi job xong" với Cài đặt (`@AppStorage`, `UserDefaults.standard`)
            notificationsEnabled: UserDefaults.standard.bool(forKey: JobNotifier.enabledKey)
        )
    }
}

/// Xin iOS cho chạy thêm một lúc sau khi app vào nền (`UIApplication.beginBackgroundTask`).
///
/// Phải gọi `end()` khi xong, kể cả khi iOS báo hết giờ (expiration handler); không thì iOS dừng hẳn app.
/// Là class `@MainActor` để expiration handler (closure `@Sendable`) giữ được nó và gọi `end()`.
@MainActor
private final class ExtraBackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    static func begin(name: String) -> ExtraBackgroundTime {
        let time = ExtraBackgroundTime()
        time.identifier = UIApplication.shared.beginBackgroundTask(withName: name) {
            backgroundLog.notice("Hết thời gian chạy thêm ở nền")
            time.end()
        }
        return time
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
