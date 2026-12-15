import CIModels
import CIShared
import Foundation
import Observation

/// Giữ "đang ở màn hình nào" của cả app: tab đang chọn và các màn đã đẩy vào trong tab Job.
///
/// Trước bài 9 mỗi View tự giữ trạng thái điều hướng của mình. Deep link và thông báo cần mở
/// một màn hình TỪ NGOÀI (app đang ở tab Cài đặt mà link chỉ tới chi tiết job), nên trạng thái
/// đó chuyển lên đây: đổi `selectedTab` hay `jobsPath` là giao diện đổi theo.
///
/// - `TabView(selection: $router.selectedTab)` trong RootView
/// - `NavigationStack(path: $router.jobsPath)` trong JobsView (iPhone)
/// - `NavigationSplitView` trong JobsView (iPad, Bài 18): job đang chọn là `selectedJobID`, đọc từ
///   cùng `jobsPath`, nên deep link, thông báo, Live Activity mở job giống hệt trên iPhone.
///
/// Mỗi cửa sổ một router (Bài 30, SceneRoot.swift): trên iPad hai cửa sổ của app mở hai tab, hai job khác
/// nhau, và mỗi cửa sổ lưu, khôi phục trạng thái của riêng nó (`SceneState`, `@SceneStorage`).
///
/// Không import SwiftUI: logic thuần, unit test chạy được cả bằng `swift test` trên Windows.
@MainActor
@Observable
public final class AppRouter {
    /// Một màn hình trong ngăn xếp của tab Job.
    public enum JobsRoute: Hashable, Sendable {
        /// Chạm vào một dòng trong danh sách: đã có sẵn dữ liệu job.
        case job(Job)
        /// Mở từ deep link hoặc thông báo: mới có id, màn hình tự tải job (JobLoaderView).
        case jobID(String)

        /// Id của job mà màn hình này hiện, dù đã có dữ liệu hay mới có id.
        public var jobID: String {
            switch self {
            case .job(let job): job.id
            case .jobID(let id): id
            }
        }
    }

    public var selectedTab: AppTab
    /// Các màn đã đẩy vào tab Job, phần tử cuối là màn đang thấy. Rỗng = đang ở danh sách.
    public var jobsPath: [JobsRoute] = []
    /// Địa chỉ máy chủ từ link `ciapp://connect?server=…` (Bài 12), chờ màn Kết nối điền vào ô
    /// địa chỉ. Màn Kết nối điền xong thì đặt lại `nil`.
    public var pendingServerAddress: String?

    /// Đã mở một link từ ngoài vào (deep link, thông báo, Spotlight, Handoff, App Intent). Khi đó không
    /// khôi phục trạng thái cũ của cửa sổ đè lên chỗ link chỉ tới (Bài 30, `restore(from:serverIdentity:)`).
    public private(set) var hasOpenedLink = false
    /// Job vừa mở lại từ trạng thái đã lưu (Bài 30), chưa chắc còn trên máy chủ. Người dùng tự mở job
    /// khác, hay link mở job, thì danh sách này trống lại.
    public internal(set) var restoredJobIDs: Set<String> = []

    public init(selectedTab: AppTab = .jobs) {
        self.selectedTab = selectedTab
    }

    /// Mở màn hình mà link chỉ tới.
    /// - Parameter isConnected: app đang kết nối máy chủ (đang hiện các tab, không hiện màn Kết nối).
    public func open(_ link: DeepLink, isConnected: Bool = true) {
        hasOpenedLink = true
        switch link {
        case .tab(let tab):
            selectedTab = tab
        case .job(let id):
            selectedTab = .jobs
            // Thay cả ngăn xếp: nút Quay lại đưa về danh sách, không về màn cũ không liên quan.
            jobsPath = [.jobID(id)]
            restoredJobIDs = []
        case .connect(let server):
            pendingServerAddress = server
            // Đang kết nối thì màn Kết nối không hiện: mở Cài đặt, nơi có nút "Ngắt kết nối".
            // Ngắt kết nối xong, màn Kết nối hiện ra với địa chỉ đã điền sẵn.
            if isConnected { selectedTab = .settings }
        }
    }

    /// Đổi máy chủ: các màn đang mở thuộc máy chủ cũ, quay về danh sách.
    public func resetJobs() {
        jobsPath = []
        restoredJobIDs = []
    }

    // MARK: - Chọn job trong split view (Bài 18)

    /// Job đang mở (màn cuối của ngăn xếp), `nil` = chưa mở job nào.
    ///
    /// Trên iPad, cột trái tô sáng dòng có id này và cột phải hiện chi tiết của nó. Đọc từ `jobsPath`
    /// chứ không giữ riêng một biến: chỉ có MỘT nguồn sự thật, nên chia đôi màn hình iPad (cửa sổ hẹp
    /// lại thành iPhone và ngược lại) vẫn mở đúng job đang xem.
    public var selectedJobID: String? {
        jobsPath.last?.jobID
    }

    /// Người dùng chọn (hoặc bỏ chọn) một job ở cột trái của split view.
    /// - Parameters:
    ///   - id: job vừa chọn, `nil` = bỏ chọn (cột phải hiện "Chọn một job").
    ///   - jobs: danh sách đang có. Job nằm trong đó thì mở thẳng bằng dữ liệu sẵn có (`.job`),
    ///     không thì màn chi tiết tự tải theo id (`.jobID`), như khi mở từ deep link.
    public func selectJob(id: String?, in jobs: [Job]) {
        guard let id else {
            resetJobs()
            return
        }
        // Chọn lại đúng job đang mở: giữ nguyên, để màn chi tiết không bị dựng lại từ đầu.
        guard id != selectedJobID else { return }
        restoredJobIDs = []
        if let job = jobs.first(where: { $0.id == id }) {
            jobsPath = [.job(job)]
        } else {
            jobsPath = [.jobID(id)]
        }
    }
}
