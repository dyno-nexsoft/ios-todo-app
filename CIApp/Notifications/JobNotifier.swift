import CIFeatures
import CIModels
import CIShared
import Foundation
import os
@preconcurrency import UserNotifications

// `@preconcurrency import`: hai hàm delegate `@MainActor` của JobNotificationDelegate nhận UNNotification /
// UNNotificationResponse từ iOS. Nếu SDK chưa đánh dấu các kiểu này là Sendable, Swift 6 chỉ cảnh báo thay vì
// báo lỗi.

/// Ghi lại đường đi của thông báo vào unified log của iOS (xem bằng app Console trên Mac, hoặc
/// `xcrun simctl spawn <máy> log show` như CI làm). Mức `.notice` để iOS lưu xuống đĩa.
/// `privacy: .public`: mặc định iOS che chuỗi động thành `<private>`.
let notificationLog = Logger(subsystem: "io.github.dynonexsoft.ciapp", category: "notifications")

/// Gửi thông báo cục bộ (local notification) khi job xong, bằng framework UserNotifications.
///
/// Thông báo cục bộ do CHÍNH app tạo ra trên iPhone, không cần máy chủ hay tài khoản Apple trả phí.
/// Push (remote notification) thì do máy chủ gửi qua APNs; CI thử loại này bằng `xcrun simctl push`
/// (xem ci/push-demo.apns). Cả hai loại đi qua cùng `JobNotificationDelegate` bên dưới khi người dùng bấm.
///
/// `struct` không gắn actor: các hàm `async` của UNUserNotificationCenter chạy ngoài main thread,
/// View chỉ chờ kết quả (Bool) nên không có dữ liệu nào phải chuyển qua lại giữa các luồng.
struct JobNotifier: JobFinishNotifying {
    /// Công tắc "Báo khi job xong" trong Cài đặt (UserDefaults).
    static let enabledKey = "notifications.jobFinished"
    /// Khoá trong `userInfo` của thông báo, chứa deep link để mở khi bấm vào.
    /// Push từ máy chủ cũng phải dùng khoá này (xem ci/push-demo.apns).
    static let linkKey = "link"

    /// Xin quyền gửi thông báo. iOS chỉ hiện hộp thoại hỏi ở LẦN ĐẦU; các lần sau trả về
    /// luôn lựa chọn cũ. Người dùng đã từ chối thì chỉ bật lại được trong app Cài đặt của iPhone.
    func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            notificationLog.notice("Xin quyền thông báo: granted=\(granted, privacy: .public)")
            return granted
        } catch {
            notificationLog.error("Xin quyền thông báo lỗi: \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// Quyền hiện tại (người dùng có thể tắt trong Cài đặt của iPhone bất cứ lúc nào).
    func isAuthorized() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    func jobFinished(_ job: Job) async {
        let content = UNMutableNotificationContent()
        content.title = Self.title(for: job)
        if let name = job.displayName {
            content.subtitle = String(localized: name)
        }
        content.body = job.failure ?? job.lastLine ?? ""
        content.sound = .default
        // Gom các thông báo job thành một nhóm trong Trung tâm thông báo
        content.threadIdentifier = "jobs"
        content.userInfo = [Self.linkKey: DeepLink.job(id: job.id).url.absoluteString]

        // trigger nil = hiện ngay. Cùng identifier thì thông báo mới thay thông báo cũ của job đó.
        let request = UNNotificationRequest(identifier: "job-finished-\(job.id)", content: content, trigger: nil)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        notificationLog.notice(
            "Job \(job.id, privacy: .public) xong. Quyền: \(settings.authorizationStatus.rawValue, privacy: .public), alert: \(settings.alertSetting.rawValue, privacy: .public)")
        do {
            try await center.add(request)
            notificationLog.notice("Đã thêm thông báo \(request.identifier, privacy: .public)")
        } catch {
            notificationLog.error("Thêm thông báo \(request.identifier, privacy: .public) lỗi: \(String(describing: error), privacy: .public)")
        }
    }

    /// "#111 · Thành công". Job không có số lần chạy thì dùng id.
    static func title(for job: Job) -> String {
        let number = job.runNumber.map { "#\($0)" } ?? job.id
        return "\(number) · \(String(localized: job.state.title))"
    }
}

/// Nhận sự kiện thông báo từ iOS. Đặt làm `UNUserNotificationCenter.current().delegate` lúc app
/// khởi động (CIApp.swift), trước khi iOS kịp báo người dùng vừa bấm vào thông báo (kể cả khi
/// app đang tắt hẳn và được mở lên chính vì cú bấm đó).
///
/// Swift 6: cả lớp KHÔNG gắn `@MainActor` (gắn cả lớp thì hàm đồng bộ của protocol không khớp được), nhưng
/// HAI HÀM `async` bên dưới thì gắn `@MainActor`. Lý do (CI run 49422583731, app crash `SIGABRT`):
/// iOS gọi bản completion handler của Objective-C; Swift tự sinh một đoạn nối, chạy hàm `async` rồi gọi
/// completion handler của UIKit. Đoạn nối chạy theo cách ly của hàm (`@isolated(any)`): hàm không gắn actor
/// thì completion handler bị gọi trên luồng nền, mà UIKit chỉ cho gọi trên main thread
/// (`-[UIApplication _performBlockAfterCATransactionCommitSynchronizes:]` dừng app bằng NSAssertion).
/// Gắn `@MainActor` thì cả hàm lẫn completion handler chạy trên main thread. Protocol cho phép hàm `async`
/// gắn actor thay cho yêu cầu không gắn actor (bên gọi vốn đã `await`).
final class JobNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let open: @MainActor @Sendable (DeepLink) -> Void

    init(open: @escaping @MainActor @Sendable (DeepLink) -> Void) {
        self.open = open
    }

    /// Thông báo đến khi app ĐANG MỞ. Mặc định iOS không hiện gì; trả về `.banner` để vẫn hiện
    /// banner trên đầu màn hình (job xong lúc bạn đang xem tab khác).
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notificationLog.notice("Thông báo đến khi app đang mở: \(notification.request.identifier, privacy: .public)")
        return [.banner, .list, .sound]
    }

    /// Người dùng bấm vào thông báo: mở deep link đi kèm.
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        notificationLog.notice("Người dùng bấm thông báo: \(response.notification.request.identifier, privacy: .public)")
        guard let text = response.notification.request.content.userInfo[JobNotifier.linkKey] as? String,
              let url = URL(string: text),
              let link = DeepLink(url: url)
        else { return }
        open(link)   // đã ở main actor
    }
}
