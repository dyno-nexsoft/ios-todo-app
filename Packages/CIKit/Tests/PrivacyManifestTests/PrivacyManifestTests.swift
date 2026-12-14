import Foundation
import Testing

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
