import Foundation
import Testing

/// Bài 25: Privacy Manifest và khoá mã hoá phải nằm TRONG app đã build, đúng bundle.
///
/// `PrivacyManifestTests` chỉ đọc file trong repo. Test này kiểm tra project.yml đưa file vào đúng target:
/// `PrivacyInfo.xcprivacy` của app ở gốc CIApp.app, của widget ở gốc CIApp.app/PlugIns/CIAppWidget.appex.
/// App Store Connect chỉ đọc file nằm trong bundle; file có trong repo mà không được build vào thì như không có.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: trên Windows không có app đã build).
/// Test host là app, nên `Bundle.main` chính là CIApp.app.
struct PrivacyManifestBundleTests {
    @Test func appBundleContainsPrivacyManifest() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                               "Không thấy PrivacyInfo.xcprivacy trong CIApp.app")
        try expectSameContent(built: url, source: .app)
    }

    @Test func widgetBundleContainsPrivacyManifest() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let url = plugIns.appendingPathComponent("CIAppWidget.appex/PrivacyInfo.xcprivacy")
        #expect(FileManager.default.fileExists(atPath: url.path), "Không thấy PrivacyInfo.xcprivacy trong CIAppWidget.appex")
        try expectSameContent(built: url, source: .widget)
    }

    /// INFOPLIST_FILE (Config/CIApp-Info.plist) được gộp vào Info.plist mà Xcode sinh ra.
    @Test func builtInfoPlistDeclaresExemptEncryptionOnly() throws {
        let info = try PrivacyManifest.load(Bundle.main.bundleURL.appendingPathComponent("Info.plist"))
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
    }

    /// Nội dung file trong app giống hệt file trong repo (Xcode có thể đổi sang plist nhị phân, nên so
    /// nội dung đã đọc, không so từng byte).
    private func expectSameContent(built url: URL, source: PrivacyManifestFile) throws {
        let built = try PrivacyManifest.load(url)
        let expected = try PrivacyManifest.load(source)
        #expect(NSDictionary(dictionary: built).isEqual(to: expected), "\(url.lastPathComponent) trong bundle khác \(source.rawValue)")
    }
}
