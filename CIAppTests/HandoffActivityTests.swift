import CIFeatures
import CIModels
import CIShared
import Foundation
import Testing
@testable import CIApp

/// Bài 30: `NSUserActivity` của Handoff (màn chi tiết job quảng bá, máy kia nhận) và đường mở chung với
/// kết quả Spotlight.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode: `NSUserActivity` không có trong Foundation
/// của Windows). Phần kiểm tra `userInfo` có unit test chạy cả trên Windows (StateRestorationTests).
struct HandoffActivityTests {
    private let job = Job(id: "j-demo-105", state: .succeeded, actionName: "xcode.test", runNumber: 105)

    /// Activity màn chi tiết quảng bá → máy kia đọc lại ra đúng job.
    @Test func advertisedActivityOpensSameJob() {
        let activity = NSUserActivity(activityType: JobHandoff.activityType)
        JobActivity.configure(activity, job: job)
        #expect(activity.isEligibleForHandoff)
        #expect(!activity.isEligibleForSearch)
        #expect(activity.requiredUserInfoKeys == JobHandoff.requiredUserInfoKeys)
        #expect(activity.title?.hasPrefix("#105") == true)
        #expect(JobActivity.deepLink(from: activity) == .job(id: "j-demo-105"))
    }

    /// `userInfo` đi sang máy khác: chỉ id job và phiên bản.
    @Test func userInfoHasNoSecrets() throws {
        let activity = NSUserActivity(activityType: JobHandoff.activityType)
        JobActivity.configure(activity, job: job)
        let keys = try #require(activity.userInfo?.keys.compactMap { $0.base as? String })
        #expect(Set(keys) == ["jobID", "version"])
    }

    /// Bản UI test dùng giống bản máy kia gửi sang.
    @Test func uiTestActivityMatchesAdvertisedOne() {
        #expect(JobActivity.deepLink(from: JobActivity.handoffActivity(forJobID: "j-demo-105"))
            == .job(id: "j-demo-105"))
    }

    /// Kết quả Spotlight đi qua cùng đường mở (`JobActivity.deepLink`).
    @Test func spotlightResultUsesSamePath() {
        #expect(JobActivity.deepLink(from: JobSpotlight.activity(forJobID: "j-demo-107")) == .job(id: "j-demo-107"))
    }

    @Test func unknownActivityIsIgnored() {
        let activity = NSUserActivity(activityType: AppIdentifiers.app + ".other")
        activity.userInfo = JobHandoff.userInfo(forJobID: "j-demo-105")
        #expect(JobActivity.deepLink(from: activity) == nil)
        #expect(JobActivity.deepLink(from: NSUserActivity(activityType: JobHandoff.activityType)) == nil)
    }

    /// Info.plist của app đã build phải khai báo loại activity, nếu không máy kia không hiện Handoff.
    @Test func infoPlistDeclaresActivityType() throws {
        let url = Bundle.main.bundleURL.appendingPathComponent("Info.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let info = try #require(plist as? [String: Any])
        let types = try #require(info["NSUserActivityTypes"] as? [String])
        #expect(types.contains(JobHandoff.activityType))
    }
}
