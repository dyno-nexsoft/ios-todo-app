import CIFeatures
import Foundation
import Testing
@testable import CIApp

/// Bài 23: Info.plist của app đã build phải cho phép làm mới nền.
///
/// Thiếu `BGTaskSchedulerPermittedIdentifiers` (hoặc sai tên) thì `BGTaskScheduler.submit` báo lỗi và
/// iOS không bao giờ chạy tác vụ; thiếu chế độ nền "fetch" thì iOS không đánh thức app. Simulator
/// không tự chạy làm mới nền, nên đây là cách duy nhất để CI biết cấu hình đúng.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: trên Windows không có app đã build).
struct BackgroundInfoPlistTests {
    private func infoPlist() throws -> [String: Any] {
        let url = Bundle.main.bundleURL.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any])
    }

    @Test func permitsAppRefreshTask() throws {
        let identifiers = try #require(try infoPlist()["BGTaskSchedulerPermittedIdentifiers"] as? [String])
        #expect(identifiers.contains(BackgroundRefresh.taskIdentifier))
    }

    @Test func enablesBackgroundFetch() throws {
        let modes = try #require(try infoPlist()["UIBackgroundModes"] as? [String])
        #expect(modes.contains("fetch"))
    }
}
