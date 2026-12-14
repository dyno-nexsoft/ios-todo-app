import Foundation
import UserNotifications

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
        return await (try? center.requestAuthorization(options: [.alert, .sound])) ?? false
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
        try? await UNUserNotificationCenter.current().add(request)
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
/// Swift 6: lớp này KHÔNG gắn `@MainActor`. iOS gọi các hàm bên dưới ngoài main thread, và
/// gắn `@MainActor` vào delegate là lỗi biên dịch hoặc crash hay gặp. Ở đây chỉ đọc chuỗi link
/// (kiểu `Sendable`) rồi chuyển sang main thread qua closure `open` đánh dấu `@MainActor`.
final class JobNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let open: @MainActor @Sendable (DeepLink) -> Void

    init(open: @escaping @MainActor @Sendable (DeepLink) -> Void) {
        self.open = open
    }

    /// Thông báo đến khi app ĐANG MỞ. Mặc định iOS không hiện gì; trả về `.banner` để vẫn hiện
    /// banner trên đầu màn hình (job xong lúc bạn đang xem tab khác).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Người dùng bấm vào thông báo: mở deep link đi kèm.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard let text = response.notification.request.content.userInfo[JobNotifier.linkKey] as? String,
              let url = URL(string: text),
              let link = DeepLink(url: url)
        else { return }
        await open(link)
    }
}
