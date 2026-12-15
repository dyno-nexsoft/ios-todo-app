import CIFeatures
import CIShared
import CoreSpotlight
import Foundation
import Testing
@testable import CIApp

/// Bài 23: đọc lại job từ `NSUserActivity` iOS đưa cho app khi người dùng chạm kết quả Spotlight.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: Core Spotlight chỉ có trên nền tảng Apple).
struct SpotlightActivityTests {
    @Test func activityOpensJob() {
        let activity = JobSpotlight.activity(forJobID: "j-demo-105")
        #expect(activity.activityType == CSSearchableItemActionType)
        #expect(activity.userInfo?[CSSearchableItemActivityIdentifier] as? String == "ciapp://job/j-demo-105")
        #expect(JobSpotlight.deepLink(from: activity) == .job(id: "j-demo-105"))
    }

    /// Loại activity khác (Handoff, Siri…) thì không mở gì.
    @Test func ignoresOtherActivities() {
        let activity = NSUserActivity(activityType: AppIdentifiers.app + ".other")
        activity.userInfo = [CSSearchableItemActivityIdentifier: "ciapp://job/j-demo-105"]
        #expect(JobSpotlight.deepLink(from: activity) == nil)
    }

    @Test func ignoresMissingIdentifier() {
        #expect(JobSpotlight.deepLink(from: NSUserActivity(activityType: CSSearchableItemActionType)) == nil)
    }
}
