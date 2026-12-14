import Foundation
import Observation

/// Giữ "đang ở màn hình nào" của cả app: tab đang chọn và các màn đã đẩy vào trong tab Job.
///
/// Trước bài 9 mỗi View tự giữ trạng thái điều hướng của mình. Deep link và thông báo cần mở
/// một màn hình TỪ NGOÀI (app đang ở tab Cài đặt mà link chỉ tới chi tiết job), nên trạng thái
/// đó chuyển lên đây: đổi `selectedTab` hay `jobsPath` là giao diện đổi theo.
///
/// - `TabView(selection: $router.selectedTab)` trong RootView
/// - `NavigationStack(path: $router.jobsPath)` trong JobsView
///
/// Không import SwiftUI: logic thuần, unit test chạy được cả bằng `swift test` trên Windows.
@MainActor
@Observable
final class AppRouter {
    /// Một màn hình trong ngăn xếp của tab Job.
    enum JobsRoute: Hashable {
        /// Chạm vào một dòng trong danh sách: đã có sẵn dữ liệu job.
        case job(Job)
        /// Mở từ deep link hoặc thông báo: mới có id, màn hình tự tải job (JobLoaderView).
        case jobID(String)
    }

    var selectedTab: AppTab
    /// Các màn đã đẩy vào tab Job, phần tử cuối là màn đang thấy. Rỗng = đang ở danh sách.
    var jobsPath: [JobsRoute] = []
    /// Địa chỉ máy chủ từ link `ciapp://connect?server=…` (Bài 12), chờ màn Kết nối điền vào ô
    /// địa chỉ. Màn Kết nối điền xong thì đặt lại `nil`.
    var pendingServerAddress: String?

    init(selectedTab: AppTab = .jobs) {
        self.selectedTab = selectedTab
    }

    /// Mở màn hình mà link chỉ tới.
    /// - Parameter isConnected: app đang kết nối máy chủ (đang hiện các tab, không hiện màn Kết nối).
    func open(_ link: DeepLink, isConnected: Bool = true) {
        switch link {
        case .tab(let tab):
            selectedTab = tab
        case .job(let id):
            selectedTab = .jobs
            // Thay cả ngăn xếp: nút Quay lại đưa về danh sách, không về màn cũ không liên quan.
            jobsPath = [.jobID(id)]
        case .connect(let server):
            pendingServerAddress = server
            // Đang kết nối thì màn Kết nối không hiện: mở Cài đặt, nơi có nút "Ngắt kết nối".
            // Ngắt kết nối xong, màn Kết nối hiện ra với địa chỉ đã điền sẵn.
            if isConnected { selectedTab = .settings }
        }
    }

    /// Đổi máy chủ: các màn đang mở thuộc máy chủ cũ, quay về danh sách.
    func resetJobs() {
        jobsPath = []
    }
}
