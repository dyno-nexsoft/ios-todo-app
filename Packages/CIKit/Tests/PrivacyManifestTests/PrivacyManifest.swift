import Foundation
import Testing

/// Một Privacy Manifest trong repo (Bài 25): của app hoặc của widget extension.
enum PrivacyManifestFile: String, CaseIterable, Sendable {
    case app = "CIApp/Resources/PrivacyInfo.xcprivacy"
    case widget = "CIAppWidget/PrivacyInfo.xcprivacy"

    /// Thư mục code biên dịch vào bundle tương ứng: `sources` của target trong project.yml và code của
    /// các module trong Packages/CIKit mà target đó phụ thuộc (`dependencies`), vì code của module được
    /// build thẳng vào app, vào widget.
    var sourceDirectories: [String] {
        switch self {
        // App dùng cả 5 module (CIWidgetUI để unit test vẽ ảnh widget trong app)
        case .app: ["CIApp", "Packages/CIKit/Sources"]
        case .widget: ["CIAppWidget", "Packages/CIKit/Sources/CIShared", "Packages/CIKit/Sources/CIModels",
                       "Packages/CIKit/Sources/CIWidgetUI"]
        }
    }

    /// Nhóm required reason API và lý do mong đợi, xem chú thích trong từng file .xcprivacy.
    var expectedReasons: [String: Set<String>] {
        switch self {
        // UserDefaults.standard, @AppStorage (CA92.1) và UserDefaults của App Group (1C8F.1)
        case .app: [PrivacyManifest.userDefaults: ["CA92.1", "1C8F.1"]]
        // Widget chỉ đọc UserDefaults của App Group
        case .widget: [PrivacyManifest.userDefaults: ["1C8F.1"]]
        }
    }
}

/// Danh sách giá trị hợp lệ của Apple và hàm đọc Privacy Manifest, dùng chung cho các test.
///
/// Nguồn: "Describing use of required reason API", TN3183 và "Describing data use in privacy manifests"
/// (developer.apple.com, mục Bundle Resources). Giá trị viết sai thì Xcode không tạo đúng Privacy Report
/// và App Store Connect coi như chưa khai báo.
enum PrivacyManifest {
    static let userDefaults = "NSPrivacyAccessedAPICategoryUserDefaults"

    /// Reason code Apple cho phép, theo từng nhóm API.
    static let allowedReasons: [String: Set<String>] = [
        "NSPrivacyAccessedAPICategoryFileTimestamp": ["DDA9.1", "C617.1", "3B52.1", "0A2A.1"],
        "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1", "8FFB.1", "3D61.1"],
        "NSPrivacyAccessedAPICategoryDiskSpace": ["85F4.1", "E174.1", "7D9E.1", "B728.1"],
        "NSPrivacyAccessedAPICategoryActiveKeyboards": ["3EC4.1", "54BD.1"],
        userDefaults: ["CA92.1", "1C8F.1", "C56D.1", "AC6B.1"],
    ]

    /// Mẫu tìm API của từng nhóm trong code Swift (tên API lấy từ tài liệu của Apple).
    /// Thêm code dùng một trong các API này thì test buộc khai báo nhóm tương ứng.
    static let apiPatterns: [String: [String]] = [
        "NSPrivacyAccessedAPICategoryFileTimestamp": [
            #"\.(creationDate|modificationDate)\b"#, #"\b(fileModificationDate|contentModificationDateKey|creationDateKey)\b"#,
            #"\b(f|l)?stat(at)?\("#, #"\bf?getattrlist(bulk|at)?\("#,
        ],
        "NSPrivacyAccessedAPICategorySystemBootTime": [#"\bsystemUptime\b"#, #"\bmach_absolute_time\("#],
        "NSPrivacyAccessedAPICategoryDiskSpace": [
            #"\bvolume(Available|Total)Capacity"#, #"\bsystem(Free)?Size\b"#, #"\bf?statv?fs\("#,
        ],
        "NSPrivacyAccessedAPICategoryActiveKeyboards": [#"\bactiveInputModes\b"#],
        userDefaults: [#"\bUserDefaults\b"#, #"@AppStorage\b"#],
    ]

    static let collectedDataTypes = Set([
        "Name", "EmailAddress", "PhoneNumber", "PhysicalAddress", "OtherUserContactInfo",
        "Health", "Fitness", "PaymentInfo", "CreditInfo", "OtherFinancialInfo",
        "PreciseLocation", "CoarseLocation", "SensitiveInfo", "Contacts",
        "EmailsOrTextMessages", "PhotosorVideos", "AudioData", "GameplayContent", "CustomerSupport", "OtherUserContent",
        "BrowsingHistory", "SearchHistory", "UserID", "DeviceID", "PurchaseHistory",
        "ProductInteraction", "AdvertisingData", "OtherUsageData",
        "CrashData", "PerformanceData", "OtherDiagnosticData",
        "EnvironmentScanning", "Hands", "Head", "OtherDataTypes",
    ].map { "NSPrivacyCollectedDataType" + $0 })

    static let purposes = Set([
        "ThirdPartyAdvertising", "DeveloperAdvertising", "Analytics",
        "ProductPersonalization", "AppFunctionality", "Other",
    ].map { "NSPrivacyCollectedDataTypePurpose" + $0 })

    /// Thư mục gốc của repo, tính từ vị trí file này (Packages/CIKit/Tests/PrivacyManifestTests/…: lùi 5 cấp).
    /// Chạy được cả `swift test` trên Windows/Linux lẫn test trên Simulator (Simulator đọc được file của
    /// máy Mac đang chạy nó). CIAppTests của Xcode biên dịch chính file này nên `#filePath` vẫn đúng.
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // PrivacyManifestTests/
        .deletingLastPathComponent()   // Tests/
        .deletingLastPathComponent()   // CIKit/
        .deletingLastPathComponent()   // Packages/
        .deletingLastPathComponent()   // gốc repo

    /// Đọc một file plist (XML hay nhị phân) thành dictionary.
    static func load(_ url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any], "\(url.lastPathComponent) không phải dictionary")
    }

    static func load(_ file: PrivacyManifestFile) throws -> [String: Any] {
        try load(repoRoot.appendingPathComponent(file.rawValue))
    }

    /// Các mục của `NSPrivacyAccessedAPITypes`, gộp thành [nhóm API: các lý do].
    static func accessedAPIReasons(in manifest: [String: Any]) throws -> [String: Set<String>] {
        let entries = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        var result: [String: Set<String>] = [:]
        for entry in entries {
            let type = try #require(entry["NSPrivacyAccessedAPIType"] as? String)
            let reasons = try #require(entry["NSPrivacyAccessedAPITypeReasons"] as? [String])
            // Apple: mỗi nhóm API một dictionary, liệt kê mọi lý do trong đó
            #expect(result[type] == nil, "Nhóm \(type) khai báo hai lần")
            #expect(!reasons.isEmpty, "Nhóm \(type) chưa có lý do")
            result[type, default: []].formUnion(reasons)
        }
        return result
    }

    static func collectedData(in manifest: [String: Any]) throws -> [[String: Any]] {
        try #require(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
    }
}
