import Foundation
import Testing
@testable import CIShared

/// Bundle ID chỉ được ghi ở những chỗ đã biết (xem `AppIdentifiers`), và các chỗ đó phải khớp nhau.
///
/// Đọc file trong repo theo đường dẫn tương đối với file test này (`#filePath`), nên chạy được bằng
/// `swift test` trên Windows lẫn CI. Đổi Bundle ID mà sót một chỗ thì test chỉ ra đúng file đó.
struct AppIdentifierUsageTests {
    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // CISharedTests/
        .deletingLastPathComponent()   // Tests/
        .deletingLastPathComponent()   // CIKit/
        .deletingLastPathComponent()   // Packages/
        .deletingLastPathComponent()   // gốc repo

    private func read(_ path: String) throws -> String {
        try String(contentsOf: Self.repoRoot.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func derivedIdentifiersStartWithBundleID() {
        let derived = [AppIdentifiers.widget, AppIdentifiers.backgroundRefreshTask, AppIdentifiers.viewJobActivity,
                       AppIdentifiers.openJobsControl, AppIdentifiers.logSubsystem] + TipProduct.allIDs
        #expect(derived.allSatisfy { $0.hasPrefix(AppIdentifiers.app) })
        #expect(AppIdentifiers.appGroup == "group." + AppIdentifiers.app)
        #expect(TipProduct.small == AppIdentifiers.app + ".tip.small")
    }

    /// Những file không hiểu biến build `$(APP_BUNDLE_ID)` phải ghi đúng Bundle ID.
    @Test(arguments: [
        ("project.yml", "APP_BUNDLE_ID: \(AppIdentifiers.app)"),
        (".github/workflows/ci.yml", "APP_BUNDLE_ID: \(AppIdentifiers.app)"),
        ("fastlane/Appfile", "app_identifier(\"\(AppIdentifiers.app)\")"),
        ("fastlane/Fastfile", "\"\(AppIdentifiers.app)\""),
        ("ci/push-demo.apns", "\"Simulator Target Bundle\": \"\(AppIdentifiers.app)\""),
    ])
    func fileDeclaresBundleID(path: String, expected: String) throws {
        #expect(try read(path).contains(expected), "\(path) phải chứa: \(expected)")
    }

    /// Cửa hàng giả của StoreKit có đúng ba gói của `TipProduct`.
    @Test func storeKitConfigurationListsTipProducts() throws {
        let json = try read("Config/Products.storekit")
        let ids = json.split(separator: "\n")
            .filter { $0.contains("\"productID\"") }
            .compactMap { $0.split(separator: "\"").dropFirst(3).first.map(String.init) }
        #expect(Set(ids) == Set(TipProduct.allIDs))
    }

    /// Info.plist và entitlements dùng biến build, không ghi tay Bundle ID.
    @Test(arguments: ["Config/CIApp-Info.plist", "Config/CIApp.entitlements", "Config/CIAppWidget.entitlements"])
    func configUsesBuildSettings(path: String) throws {
        #expect(try !read(path).contains(AppIdentifiers.app), "\(path): dùng $(APP_BUNDLE_ID) hoặc $(APP_GROUP_ID)")
    }

    /// Code Swift dùng `AppIdentifiers`, không ghi chuỗi Bundle ID ở chỗ khác.
    @Test func swiftSourcesUseAppIdentifiers() throws {
        let folders = ["CIApp", "CIAppTests", "CIAppUITests", "CIAppWidget", "Packages/CIKit/Sources", "Packages/CIKit/Tests"]
        var offenders: [String] = []
        for folder in folders {
            let root = Self.repoRoot.appendingPathComponent(folder)
            guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in files where url.pathExtension == "swift" {
                guard url.lastPathComponent != "AppIdentifiers.swift" else { continue }
                if try String(contentsOf: url, encoding: .utf8).contains(AppIdentifiers.app) {
                    offenders.append(url.lastPathComponent)
                }
            }
        }
        #expect(offenders.isEmpty, "Ghi tay Bundle ID, hãy dùng AppIdentifiers: \(offenders)")
    }
}
