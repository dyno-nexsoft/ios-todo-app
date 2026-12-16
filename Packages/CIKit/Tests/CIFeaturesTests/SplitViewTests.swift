import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels

// Bài 18: giao diện iPad với NavigationSplitView. Job đang chọn ở cột trái đọc từ cùng
// `AppRouter.jobsPath` với NavigationStack của iPhone. Logic thuần, chạy được bằng `swift test` trên Windows.

@MainActor
struct JobSelectionTests {
    private let jobs = [Job(id: "j-107", state: .failed), Job(id: "j-106", state: .succeeded)]

    @Test func nothingSelectedAtStart() {
        #expect(AppRouter().selectedJobID == nil)
    }

    /// Id đọc được từ cả hai kiểu route: chạm vào dòng (`.job`) và deep link (`.jobID`).
    @Test func selectedIDComesFromLastRoute() {
        let router = AppRouter()
        router.jobsPath = [.job(jobs[0])]
        #expect(router.selectedJobID == "j-107")

        router.jobsPath = [.jobID("j-1"), .jobID("j-2")]
        #expect(router.selectedJobID == "j-2")
    }

    /// Job có trong danh sách: mở thẳng bằng dữ liệu sẵn có, không phải tải lại.
    @Test func selectingLoadedJobUsesItsData() {
        let router = AppRouter()
        router.selectJob(id: "j-106", in: jobs)
        #expect(router.jobsPath == [.job(jobs[1])])
        #expect(router.selectedJobID == "j-106")
    }

    /// Job không có trong danh sách (đang lọc, chưa tải tới): màn chi tiết tự tải theo id.
    @Test func selectingUnknownJobLoadsByID() {
        let router = AppRouter()
        router.selectJob(id: "j-50", in: jobs)
        #expect(router.jobsPath == [.jobID("j-50")])
    }

    /// Chọn job khác thay hẳn ngăn xếp, không chồng thêm lên job cũ.
    @Test func selectingAnotherJobReplacesPath() {
        let router = AppRouter()
        router.selectJob(id: "j-107", in: jobs)
        router.selectJob(id: "j-106", in: jobs)
        #expect(router.jobsPath == [.job(jobs[1])])
    }

    @Test func deselectingShowsPlaceholder() {
        let router = AppRouter()
        router.selectJob(id: "j-107", in: jobs)
        router.selectJob(id: nil, in: jobs)
        #expect(router.jobsPath.isEmpty)
        #expect(router.selectedJobID == nil)
    }

    /// Chọn lại đúng job đang mở giữ nguyên route: màn chi tiết không bị dựng lại, kể cả khi
    /// job đó được mở từ deep link (`.jobID`) mà giờ đã có trong danh sách.
    @Test func reselectingSameJobKeepsRoute() {
        let router = AppRouter()
        router.open(.job(id: "j-107"))
        router.selectJob(id: "j-107", in: jobs)
        #expect(router.jobsPath == [.jobID("j-107")])
    }
}

/// Deep link, thông báo, Live Activity đều đi qua `AppRouter.open`: cột trái của split view
/// phải tô sáng đúng job mà link chỉ tới.
@MainActor
struct SplitViewDeepLinkTests {
    @Test func jobLinkSelectsJobInSplitView() {
        let router = AppRouter(selectedTab: .status)
        router.open(.job(id: "j-demo-105"))
        #expect(router.selectedTab == .jobs)
        #expect(router.selectedJobID == "j-demo-105")
    }

    /// Đang xem một job trên iPad thì link tới job khác đổi lựa chọn, không giữ job cũ.
    @Test func jobLinkReplacesCurrentSelection() {
        let router = AppRouter()
        router.selectJob(id: "j-demo-107", in: [Job(id: "j-demo-107", state: .failed)])
        router.open(.job(id: "j-demo-105"))
        #expect(router.jobsPath == [.jobID("j-demo-105")])
        #expect(router.selectedJobID == "j-demo-105")
    }

    /// Link mở tab khác không bỏ chọn job: quay lại tab Job vẫn thấy job đang xem.
    @Test func tabLinkKeepsSelection() {
        let router = AppRouter()
        router.open(.job(id: "j-demo-105"))
        router.open(.tab(.build))
        #expect(router.selectedJobID == "j-demo-105")
    }

    /// Đổi máy chủ: job đang chọn thuộc máy chủ cũ, cột phải về "Chọn một job".
    @Test func resetClearsSelection() {
        let router = AppRouter()
        router.open(.job(id: "j-demo-105"))
        router.resetJobs()
        #expect(router.selectedJobID == nil)
    }
}

struct ReadableWidthTests {
    /// iPhone (kể cả Pro Max nằm ngang trong tương lai) và cột hẹp: không thêm lề.
    @Test(arguments: [320.0, 440.0, 700.0])
    func noMarginOnNarrowScreens(width: Double) {
        #expect(ReadableWidth.horizontalMargin(containerWidth: CGFloat(width)) == 0)
    }

    /// iPad 11 inch nằm ngang (1.180 điểm): nội dung rộng 700, lề mỗi bên 240.
    @Test func centersContentOnWideScreens() {
        #expect(ReadableWidth.horizontalMargin(containerWidth: 1180) == 240)
    }

    /// Làm tròn xuống: lề cộng nội dung không bao giờ rộng hơn màn hình.
    @Test func roundsDown() {
        let margin = ReadableWidth.horizontalMargin(containerWidth: 1001)
        #expect(margin == 150)
        #expect(margin * 2 + ReadableWidth.maxWidth <= 1001)
    }

    /// Cột hẹp hơn `maxWidth` (cột chi tiết job): `nil`, giữ lề mặc định của List thay vì đặt lề 0.
    @Test(arguments: [320.0, 500.0, 700.0])
    func keepsSystemMarginInNarrowColumns(width: Double) {
        #expect(ReadableWidth.contentMargin(containerWidth: CGFloat(width)) == nil)
    }

    /// Rộng hơn `maxWidth`: lề để nội dung rộng `maxWidth`, như `horizontalMargin`.
    @Test func centersContentWhenWiderThanMaxWidth() {
        #expect(ReadableWidth.contentMargin(containerWidth: 1180) == 240)
    }
}
