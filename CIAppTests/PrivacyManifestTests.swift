import Foundation
import Testing

/// Một Privacy Manifest trong repo (Bài 25): của app hoặc của widget extension.
enum PrivacyManifestFile: String, CaseIterable, Sendable {
    case app = "CIApp/Resources/PrivacyInfo.xcprivacy"
    case widget = "CIAppWidget/PrivacyInfo.xcprivacy"

    /// Thư mục code biên dịch vào bundle tương ứng (khớp `sources` trong project.yml).
    var sourceDirectories: [String] {
        switch self {
        case .app: ["CIApp"]
        case .widget: ["CIAppWidget", "CIApp/WidgetShared", "CIApp/Shared"]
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

    /// Thư mục gốc của repo, tính từ vị trí file test này (CIAppTests/…). Chạy được cả `swift test` trên
    /// Windows/Linux lẫn test trên Simulator (Simulator đọc được file của máy Mac đang chạy nó).
    static let repoRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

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

/// Bài 25: Privacy Manifest của app và widget, đọc thẳng file trong repo.
///
/// Chạy cả trên Windows (`swift test`) và CI macOS. Bản đã build vào app do `PrivacyManifestBundleTests`
/// kiểm tra (chỉ trên macOS).
struct PrivacyManifestTests {
    @Test(arguments: PrivacyManifestFile.allCases)
    func declaresNoTracking(_ file: PrivacyManifestFile) throws {
        let manifest = try PrivacyManifest.load(file)
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyTrackingDomains"] as? [String])?.isEmpty == true)
    }

    @Test(arguments: PrivacyManifestFile.allCases)
    func usesOnlyApprovedReasonCodes(_ file: PrivacyManifestFile) throws {
        let reasons = try PrivacyManifest.accessedAPIReasons(in: PrivacyManifest.load(file))
        for (type, codes) in reasons {
            let allowed = try #require(PrivacyManifest.allowedReasons[type], "Nhóm API không có trong danh sách: \(type)")
            #expect(codes.isSubset(of: allowed), "Lý do không hợp lệ cho \(type): \(codes.subtracting(allowed).sorted())")
        }
    }

    @Test(arguments: PrivacyManifestFile.allCases)
    func declaresExpectedReasons(_ file: PrivacyManifestFile) throws {
        let reasons = try PrivacyManifest.accessedAPIReasons(in: PrivacyManifest.load(file))
        #expect(reasons == file.expectedReasons)
    }

    /// Quét code Swift của bundle: dùng API của nhóm nào thì manifest phải khai báo nhóm đó.
    @Test(arguments: PrivacyManifestFile.allCases)
    func sourceCodeUsesOnlyDeclaredAPICategories(_ file: PrivacyManifestFile) throws {
        let declared = try Set(PrivacyManifest.accessedAPIReasons(in: PrivacyManifest.load(file)).keys)
        // `.simple`: `\b` là ranh giới giữa chữ/số/_ và ký tự khác. Mặc định Swift Regex dùng ranh giới từ
        // Unicode, coi "processInfo.systemUptime" là MỘT từ nên `\bsystemUptime` không khớp.
        let regexes = try PrivacyManifest.apiPatterns.mapValues { patterns in
            try patterns.map { try Regex($0).wordBoundaryKind(.simple) }
        }
        var used: [String: String] = [:]   // nhóm API → file đầu tiên dùng nó
        var scannedFiles = 0
        for directory in file.sourceDirectories {
            let base = PrivacyManifest.repoRoot.appendingPathComponent(directory)
            let enumerator = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                scannedFiles += 1
                let source = try String(contentsOf: url, encoding: .utf8)
                for (type, patterns) in regexes where used[type] == nil && patterns.contains(where: { source.contains($0) }) {
                    used[type] = "\(directory)/…/\(url.lastPathComponent)"
                }
            }
        }
        #expect(scannedFiles > 0, "Không thấy file Swift nào trong \(file.sourceDirectories)")
        for (type, location) in used.sorted(by: { $0.key < $1.key }) {
            #expect(declared.contains(type), "\(location) dùng API nhóm \(type) nhưng \(file.rawValue) chưa khai báo")
        }
        // Chiều ngược lại: khai báo nhóm nào thì code phải thật sự dùng (không khai báo thừa)
        #expect(declared.isSubset(of: Set(used.keys)), "Khai báo thừa: \(declared.subtracting(used.keys).sorted())")
    }

    @Test(arguments: PrivacyManifestFile.allCases)
    func collectedDataUsesApprovedValues(_ file: PrivacyManifestFile) throws {
        for entry in try PrivacyManifest.collectedData(in: PrivacyManifest.load(file)) {
            let type = try #require(entry["NSPrivacyCollectedDataType"] as? String)
            #expect(PrivacyManifest.collectedDataTypes.contains(type), "Loại dữ liệu không hợp lệ: \(type)")
            #expect(entry["NSPrivacyCollectedDataTypeLinked"] is Bool, "\(type) thiếu Linked")
            // App không tracking: mọi loại dữ liệu đều Tracking = false (khớp NSPrivacyTracking)
            #expect(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool == false, "\(type): Tracking phải là false")
            let purposes = try #require(entry["NSPrivacyCollectedDataTypePurposes"] as? [String])
            #expect(!purposes.isEmpty && Set(purposes).isSubset(of: PrivacyManifest.purposes), "\(type): mục đích không hợp lệ \(purposes)")
        }
    }

    /// Dữ liệu Firebase gửi đi (Bài 20) phải có trong manifest của app.
    @Test func appDeclaresFirebaseData() throws {
        let app = try PrivacyManifest.collectedData(in: PrivacyManifest.load(.app))
        let types = Set(app.compactMap { $0["NSPrivacyCollectedDataType"] as? String })
        #expect(types.count == app.count, "Mỗi loại dữ liệu chỉ khai báo một lần")
        #expect(types == [
            "NSPrivacyCollectedDataTypeCrashData",            // Crashlytics
            "NSPrivacyCollectedDataTypeOtherDiagnosticData",  // lỗi non-fatal
            "NSPrivacyCollectedDataTypePerformanceData",      // FirebaseSessions
            "NSPrivacyCollectedDataTypeProductInteraction",   // sự kiện Analytics
            "NSPrivacyCollectedDataTypeDeviceID",             // app instance id
            "NSPrivacyCollectedDataTypeCoarseLocation",       // vị trí chung từ IP
            "NSPrivacyCollectedDataTypePurchaseHistory",      // giao dịch StoreKit
        ])
        // Không có tài khoản người dùng: không dữ liệu nào gắn với danh tính
        #expect(app.allSatisfy { $0["NSPrivacyCollectedDataTypeLinked"] as? Bool == false })
    }

    /// Widget không có Firebase, không gửi dữ liệu nào ra khỏi máy.
    @Test func widgetCollectsNothing() throws {
        #expect(try PrivacyManifest.collectedData(in: PrivacyManifest.load(.widget)).isEmpty)
    }

    /// Info.plist viết tay của app khai báo chỉ dùng mã hoá được miễn (HTTPS chuẩn của iOS).
    @Test func infoPlistDeclaresExemptEncryptionOnly() throws {
        let info = try PrivacyManifest.load(PrivacyManifest.repoRoot.appendingPathComponent("Config/CIApp-Info.plist"))
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
    }
}
