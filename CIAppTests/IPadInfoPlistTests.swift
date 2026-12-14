import Foundation
import Testing

/// Bài 18: Info.plist của app đã build (do Xcode sinh từ project.yml) phải khai báo iPad.
///
/// Đọc thẳng file Info.plist trong CIApp.app thay vì `Bundle.main.object(forInfoDictionaryKey:)`:
/// Bundle tự gộp các khoá theo thiết bị ("~ipad" chỉ có tác dụng trên iPad), mà test chạy trên
/// iPhone Simulator. Test host là app, nên `Bundle.main` chính là CIApp.app.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: trên Windows không có app đã build).
struct IPadInfoPlistTests {
    private func infoPlist() throws -> [String: Any] {
        let url = Bundle.main.bundleURL.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any])
    }

    /// TARGETED_DEVICE_FAMILY "1,2" → UIDeviceFamily [1, 2]: iPhone và iPad.
    @Test func supportsIPhoneAndIPad() throws {
        let families = try #require(try infoPlist()["UIDeviceFamily"] as? [Int])
        #expect(Set(families) == [1, 2])
    }

    /// iPad xoay được cả bốn hướng (điều kiện để chia đôi màn hình), iPhone vẫn chỉ dựng dọc.
    @Test func iPadSupportsEveryOrientation() throws {
        let info = try infoPlist()
        let iPad = try #require(info["UISupportedInterfaceOrientations~ipad"] as? [String])
        #expect(Set(iPad) == [
            "UIInterfaceOrientationPortrait",
            "UIInterfaceOrientationPortraitUpsideDown",
            "UIInterfaceOrientationLandscapeLeft",
            "UIInterfaceOrientationLandscapeRight",
        ])
        #expect(info["UISupportedInterfaceOrientations"] as? [String] == ["UIInterfaceOrientationPortrait"])
    }
}
