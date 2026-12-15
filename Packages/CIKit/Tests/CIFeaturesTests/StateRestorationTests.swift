import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 30: khôi phục trạng thái cửa sổ (`@SceneStorage`) và Handoff (`NSUserActivity`). Phần ở đây là
// logic thuần: đọc, ghi, kiểm tra bản lưu, `userInfo` ↔ deep link. Chạy được bằng `swift test` trên Windows.

/// Máy chủ dữ liệu mẫu, như `ServerStore.restorationIdentity` trả về khi dùng demo.
private let demo = SceneRestoration.demoServerIdentity

@MainActor
struct SceneStateCodingTests {
    @Test func roundTrip() {
        let state = SceneState(tab: "jobs", jobIDs: ["j-1", "j/2 có dấu"], server: "abc")
        #expect(SceneRestoration.decode(SceneRestoration.encode(state)) == state)
    }

    /// Cùng trạng thái luôn ra cùng chuỗi (khoá xếp theo thứ tự): `@SceneStorage` không bị ghi lại vô ích.
    @Test func encodingIsStable() {
        let state = SceneState(tab: "build", jobIDs: [], server: nil)
        let text = SceneRestoration.encode(state)
        #expect(text == SceneRestoration.encode(state))
        #expect(text.contains("\"version\":1"))
    }

    /// Bản lưu phiên bản 1 đã nằm trên máy người dùng: bản app nào sau này cũng phải đọc được nó.
    /// Chuỗi viết tay, không dựng bằng `encode`, để đổi `SceneState` mà quên giữ định dạng cũ là test đỏ.
    @Test func readsVersionOneWrittenByHand() {
        let saved = #"{"jobIDs":["j-demo-105"],"server":"0123456789abcdef","tab":"status","version":1}"#
        #expect(SceneRestoration.decode(saved)
            == SceneState(version: 1, tab: "status", jobIDs: ["j-demo-105"], server: "0123456789abcdef"))
    }

    /// Chưa lưu lần nào (`@SceneStorage` trả giá trị mặc định là chuỗi rỗng), bản lưu hỏng, sai kiểu.
    @Test(arguments: ["", "{", "null", "[]", "{\"version\":\"1\"}", "{\"version\":1}", "{\"version\":1,\"tab\":3,\"jobIDs\":[]}"])
    func ignoresBrokenData(_ text: String) {
        #expect(SceneRestoration.decode(text) == nil)
        #expect(SceneRestoration.restored(from: text, currentServer: demo) == nil)
    }

    /// Bản do phiên bản app mới hơn ghi (người dùng cài lại bản cũ) hoặc số phiên bản lạ: bỏ qua, không đoán.
    @Test(arguments: [0, 2, 99, -1])
    func ignoresUnknownVersions(_ version: Int) {
        let text = SceneRestoration.encode(SceneState(version: version, tab: "jobs", jobIDs: ["j-1"], server: nil))
        #expect(SceneRestoration.decode(text) == nil)
    }

    /// Khoá lạ (bản app mới hơn thêm trường nhưng vẫn là phiên bản 1) không làm hỏng việc đọc.
    @Test func ignoresExtraKeys() {
        let saved = #"{"jobIDs":[],"server":null,"tab":"build","version":1,"zoom":2}"#
        #expect(SceneRestoration.decode(saved)?.tab == "build")
    }
}

@MainActor
struct SceneRestoredTests {
    private func saved(tab: String = "jobs", jobIDs: [String] = ["j-demo-105"], server: String? = demo) -> String {
        SceneRestoration.encode(SceneState(tab: tab, jobIDs: jobIDs, server: SceneRestoration.serverFingerprint(server)))
    }

    @Test func sameServerRestoresTabAndJobs() {
        let restored = SceneRestoration.restored(from: saved(tab: "build"), currentServer: demo)
        #expect(restored == .init(tab: .build, jobIDs: ["j-demo-105"]))
    }

    /// Người dùng đã đổi máy chủ (có khi ở cửa sổ khác): job cũ không mở được, tab thì vẫn giữ.
    @Test func otherServerKeepsOnlyTab() {
        let text = saved(tab: "status", server: "https://a.example")
        #expect(SceneRestoration.restored(from: text, currentServer: "https://b.example")
            == .init(tab: .status, jobIDs: []))
        #expect(SceneRestoration.restored(from: text, currentServer: nil) == .init(tab: .status, jobIDs: []))
    }

    /// Lúc lưu chưa kết nối: không có job nào để mở.
    @Test func savedWhileDisconnectedHasNoJobs() {
        #expect(SceneRestoration.restored(from: saved(tab: "settings", server: nil), currentServer: demo)
            == .init(tab: .settings, jobIDs: []))
    }

    /// Bản app sau bỏ hoặc đổi tên một tab: giữ tab mặc định, job vẫn mở lại được.
    @Test func unknownTabIsIgnored() {
        #expect(SceneRestoration.restored(from: saved(tab: "history"), currentServer: demo)
            == .init(tab: nil, jobIDs: ["j-demo-105"]))
        #expect(SceneRestoration.restored(from: saved(tab: "history", jobIDs: []), currentServer: demo) == nil)
    }

    /// Id rỗng, quá dài, có ký tự điều khiển (bản lưu bị sửa tay, hỏng): bỏ id đó, giữ id tốt.
    @Test func invalidJobIDsAreDropped() {
        let ids = ["", "j-1", String(repeating: "x", count: 201), "j\n2", "j-3"]
        #expect(SceneRestoration.restored(from: saved(jobIDs: ids), currentServer: demo)?.jobIDs == ["j-1", "j-3"])
    }

    /// Ngăn xếp dài bất thường: không mở hàng loạt màn, về danh sách.
    @Test func tooManyJobsAreDropped() {
        let ids = (1...11).map { "j-\($0)" }
        #expect(SceneRestoration.restored(from: saved(jobIDs: ids), currentServer: demo) == .init(tab: .jobs, jobIDs: []))
    }

    @Test func searchTextIsLimited() {
        #expect(SceneRestoration.searchText("lỗi build") == "lỗi build")
        #expect(SceneRestoration.searchText(String(repeating: "a", count: 500)).count == 200)
    }
}

@MainActor
struct ServerFingerprintTests {
    /// Cùng địa chỉ luôn ra cùng dấu, trên mọi máy, mọi lần chạy (không dùng `hashValue`).
    /// Giá trị chuẩn của FNV-1a 64 bit: chuỗi rỗng là 0xcbf29ce484222325, "a" là 0xaf63dc4c8601ec8c.
    @Test func matchesPublishedFNV1aValues() {
        #expect(SceneRestoration.serverFingerprint("a") == "af63dc4c8601ec8c")
        #expect(SceneRestoration.serverFingerprint("foobar") == "85944171f73967e8")
        // Ví dụ bản lưu trong docs/bai-30-khoi-phuc-trang-thai.md
        #expect(SceneRestoration.serverFingerprint(demo) == "a5e41b674276d396")
    }

    @Test func differsPerServerAndHidesAddress() throws {
        let first = try #require(SceneRestoration.serverFingerprint("https://ci.local:8443"))
        let second = try #require(SceneRestoration.serverFingerprint("https://ci.local:8444"))
        #expect(first != second)
        #expect(first.count == 16)
        #expect(!first.contains("ci.local"))
    }

    @Test func noServerHasNoFingerprint() {
        #expect(SceneRestoration.serverFingerprint(nil) == nil)
        #expect(SceneRestoration.serverFingerprint("") == nil)
    }
}

@MainActor
struct RouterRestorationTests {
    @Test func snapshotStoresOnlyIDs() {
        let router = AppRouter()
        router.selectedTab = .jobs
        router.jobsPath = [.job(Job(id: "j-107", state: .failed)), .jobID("j-108")]
        let state = router.sceneState(serverIdentity: demo)
        #expect(state == SceneState(tab: "jobs", jobIDs: ["j-107", "j-108"],
                                    server: SceneRestoration.serverFingerprint(demo)))
    }

    /// Lưu rồi mở lại: job đã chạm vào (có dữ liệu) mở lại bằng id, màn chi tiết tự tải bản mới.
    @Test func restoreOpensJobsByID() {
        let before = AppRouter()
        before.selectedTab = .jobs
        before.jobsPath = [.job(Job(id: "j-107", state: .running))]
        let text = SceneRestoration.encode(before.sceneState(serverIdentity: demo))

        let after = AppRouter()
        #expect(after.restore(from: text, serverIdentity: demo))
        #expect(after.jobsPath == [.jobID("j-107")])
        #expect(after.restoredJobIDs == ["j-107"])
    }

    @Test func restoreTabOnly() {
        let router = AppRouter()
        let text = SceneRestoration.encode(SceneState(tab: "settings", jobIDs: [], server: nil))
        #expect(router.restore(from: text, serverIdentity: nil))
        #expect(router.selectedTab == .settings)
        #expect(router.jobsPath.isEmpty)
    }

    @Test func nothingToRestore() {
        let router = AppRouter(selectedTab: .build)
        #expect(!router.restore(from: "", serverIdentity: demo))
        #expect(!router.restore(from: "rác", serverIdentity: demo))
        #expect(router.selectedTab == .build)
        #expect(router.jobsPath.isEmpty)
    }

    /// App mở bằng link (thông báo, Spotlight, Handoff) TRƯỚC lúc khôi phục: link thắng.
    @Test func linkOpenedBeforeRestoreWins() {
        let router = AppRouter()
        router.open(.job(id: "j-200"))
        let text = SceneRestoration.fixture(.openJob)
        #expect(!router.restore(from: text, serverIdentity: demo))
        #expect(router.jobsPath == [.jobID("j-200")])
    }

    /// Link tới SAU lúc khôi phục: thay chỗ vừa khôi phục, job của link không bị coi là job khôi phục.
    @Test func linkOpenedAfterRestoreReplacesIt() {
        let router = AppRouter()
        router.restore(from: SceneRestoration.fixture(.openJob), serverIdentity: demo)
        router.open(.job(id: "j-200"))
        #expect(router.jobsPath == [.jobID("j-200")])
        #expect(router.restoredJobIDs.isEmpty)
        #expect(!router.discardRestoredJob(id: "j-200"))
    }

    /// Job khôi phục không còn trên máy chủ: bỏ màn của nó, về danh sách.
    @Test func discardsMissingRestoredJob() {
        let router = AppRouter()
        router.restore(from: SceneRestoration.fixture(.deletedJob), serverIdentity: demo)
        #expect(router.jobsPath == [.jobID("j-demo-999")])
        #expect(router.discardRestoredJob(id: "j-demo-999"))
        #expect(router.jobsPath.isEmpty)
        #expect(router.restoredJobIDs.isEmpty)
        #expect(!router.discardRestoredJob(id: "j-demo-999"))
    }

    /// Job người dùng tự chọn, hay về danh sách rồi: không còn là job khôi phục.
    @Test func userNavigationForgetsRestoredJobs() {
        let router = AppRouter()
        router.restore(from: SceneRestoration.fixture(.openJob), serverIdentity: demo)
        router.selectJob(id: "j-demo-106", in: [])
        #expect(router.restoredJobIDs.isEmpty)

        router.restore(from: SceneRestoration.fixture(.openJob), serverIdentity: demo)
        router.resetJobs()
        #expect(router.restoredJobIDs.isEmpty)
    }

    @Test func onlyNotFoundCountsAsMissingJob() {
        #expect(SceneRestoration.isMissingJob(CIError.server(status: 404, code: "job.unknown", message: "")))
        #expect(SceneRestoration.isMissingJob(CIError.server(status: 410, code: "gone", message: "")))
        #expect(!SceneRestoration.isMissingJob(CIError.server(status: 500, code: "boom", message: "")))
        #expect(!SceneRestoration.isMissingJob(CIError.transport("offline")))
        #expect(!SceneRestoration.isMissingJob(CancellationError()))
    }

    /// Trạng thái giả lập của UI test (`LaunchArgument.savedScene`) cho đúng kết quả UI test mong đợi.
    @Test func uiTestFixtures() {
        func restored(_ fixture: SavedSceneFixture) -> SceneRestoration.Restored? {
            SceneRestoration.restored(from: SceneRestoration.fixture(fixture), currentServer: demo)
        }
        #expect(restored(.openJob) == .init(tab: .jobs, jobIDs: ["j-demo-105"]))
        #expect(restored(.deletedJob) == .init(tab: .jobs, jobIDs: ["j-demo-999"]))
        #expect(restored(.otherServer) == .init(tab: .status, jobIDs: []))
        #expect(restored(.newerVersion) == nil)
        #expect(restored(.corrupted) == nil)
    }
}

@MainActor
struct JobHandoffTests {
    @Test func userInfoRoundTrip() {
        let info = JobHandoff.userInfo(forJobID: "j-demo-105")
        #expect(JobHandoff.deepLink(activityType: JobHandoff.activityType, userInfo: info) == .job(id: "j-demo-105"))
    }

    /// Activity đi sang máy khác: chỉ có id job và phiên bản, không có API key, máy chủ, log.
    @Test func userInfoHasOnlyJobIDAndVersion() {
        let info = JobHandoff.userInfo(forJobID: "j-1")
        #expect(Set(info.keys.compactMap { $0.base as? String }) == ["jobID", "version"])
        #expect(Set(info.keys.compactMap { $0.base as? String }) == JobHandoff.requiredUserInfoKeys)
    }

    @Test func otherActivityTypesAreIgnored() {
        let info = JobHandoff.userInfo(forJobID: "j-1")
        #expect(JobHandoff.deepLink(activityType: "com.apple.corespotlightitem", userInfo: info) == nil)
        #expect(JobHandoff.deepLink(activityType: AppIdentifiers.app + ".other", userInfo: info) == nil)
    }

    /// Máy kia chạy bản app khác, hoặc dữ liệu thiếu, sai kiểu: bỏ qua, không mở màn hình sai.
    @Test(arguments: [
        nil,
        [:],
        ["jobID": "j-1"],
        ["jobID": "j-1", "version": 2],
        ["jobID": "j-1", "version": "1"],
        ["jobID": 105, "version": 1],
        ["jobID": "", "version": 1],
        ["jobID": "j\u{0}1", "version": 1],
        ["jobID": String(repeating: "x", count: 201), "version": 1],
    ] as [[String: any Sendable]?])
    func rejectsBadUserInfo(_ info: [String: any Sendable]?) {
        let userInfo = info.map { dictionary in
            Dictionary(uniqueKeysWithValues: dictionary.map { (AnyHashable($0.key), $0.value as Any) })
        }
        #expect(JobHandoff.deepLink(activityType: JobHandoff.activityType, userInfo: userInfo) == nil)
    }

    @Test func titleMatchesSpotlight() {
        let job = Job(id: "j-105", state: .succeeded, actionName: "xcode.test", runNumber: 105)
        #expect(JobHandoff.title(for: job, displayName: "Chạy test") == "#105 · Chạy test")
        #expect(JobHandoff.title(for: job, displayName: nil) == "#105 · xcode.test")
        #expect(JobHandoff.title(for: job, displayName: "Chạy test")
            == JobSpotlight.entry(for: job, displayName: "Chạy test", stateTitle: "Thành công").title)
    }
}
