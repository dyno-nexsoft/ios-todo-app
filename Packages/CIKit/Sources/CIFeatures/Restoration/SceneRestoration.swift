import CINetworking
import CIShared
import Foundation

/// Trạng thái của MỘT cửa sổ (scene) cần nhớ để mở lại đúng chỗ (Bài 30): tab đang chọn và các job
/// đang mở trong tab Job.
///
/// Lưu bằng `@SceneStorage` (xem SceneRoot.swift): mỗi cửa sổ một bản, iOS giữ cùng ảnh chụp của cửa
/// sổ và chỉ trả lại khi chính hệ thống đã tắt app (thiếu bộ nhớ, app ở nền lâu). Người dùng vuốt app
/// khỏi màn hình đa nhiệm thì iOS bỏ luôn bản này. Xem docs/bai-30-khoi-phuc-trang-thai.md.
///
/// Chỉ lưu **id** của job, không lưu cả `Job`: mở lại sau vài giờ thì dữ liệu cũ đã sai (job đang chạy
/// giờ đã xong), và job có thể không còn. Màn chi tiết tải lại job theo id, như khi mở từ deep link.
public struct SceneState: Codable, Equatable, Sendable {
    /// Phiên bản của định dạng. Đổi cấu trúc thì tăng số này và viết cách đọc bản cũ trong
    /// `SceneRestoration.decode`: bản cũ vẫn nằm trên máy người dùng sau khi cập nhật app.
    public static let currentVersion = 1

    public var version: Int
    /// Tên tab (`AppTab.rawValue`). Lưu chuỗi chứ không lưu enum: bản app sau bỏ một tab thì bản lưu
    /// cũ vẫn đọc được, chỉ tab đó bị bỏ qua.
    public var tab: String
    /// Id các job đã mở trong tab Job, job cuối là màn đang thấy. Rỗng = đang ở danh sách.
    public var jobIDs: [String]
    /// Dấu của máy chủ lúc lưu (`SceneRestoration.serverFingerprint`), không phải địa chỉ máy chủ.
    /// `nil` = lúc đó chưa kết nối.
    public var server: String?

    public init(version: Int = SceneState.currentVersion, tab: String, jobIDs: [String], server: String?) {
        self.version = version
        self.tab = tab
        self.jobIDs = jobIDs
        self.server = server
    }
}

/// Đọc, ghi và kiểm tra trạng thái đã lưu của cửa sổ (Bài 30).
///
/// Mọi thứ đọc từ bản lưu đều coi là **không đáng tin**: bản lưu có thể do phiên bản app cũ hơn (hoặc
/// mới hơn, khi người dùng cài lại bản cũ) ghi ra, job đã bị xoá, người dùng đã đổi máy chủ ở cửa sổ khác.
/// Gặp gì lạ thì bỏ qua phần đó và mở app như bình thường, không bao giờ dừng app.
///
/// Không import SwiftUI: unit test chạy được bằng `swift test` trên Windows.
public enum SceneRestoration {
    /// Khoá `@SceneStorage` của trạng thái cửa sổ. Đã lưu trên máy người dùng: đổi tên là mất bản cũ.
    public static let storageKey = "scene.state"
    /// Khoá `@SceneStorage` của chữ trong ô tìm kiếm ở tab Job.
    public static let searchStorageKey = "scene.jobs.searchText"
    /// Tên dùng làm dấu máy chủ của chế độ dữ liệu mẫu (ServerStore.restorationIdentity).
    public static let demoServerIdentity = "demo"

    /// Giới hạn cho dữ liệu đọc lại: bản lưu hỏng hay bị sửa tay cũng không làm app mở hàng nghìn màn.
    static let maximumJobIDLength = 200
    static let maximumPathLength = 10
    static let maximumSearchLength = 200

    /// Phần khôi phục được sau khi đã kiểm tra.
    public struct Restored: Equatable, Sendable {
        /// Tab đã lưu, `nil` = tên tab lạ (bản app khác), giữ tab mặc định.
        public let tab: AppTab?
        /// Job cần mở lại. Rỗng khi máy chủ đã đổi hoặc id không hợp lệ.
        public let jobIDs: [String]
    }

    // MARK: - Ghi, đọc

    /// Đổi trạng thái thành chuỗi JSON để `@SceneStorage` lưu (kiểu `String` lưu được trực tiếp).
    public static func encode(_ state: SceneState) -> String {
        let encoder = JSONEncoder()
        // Thứ tự khoá cố định: cùng trạng thái luôn ra cùng chuỗi
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Đọc lại chuỗi đã lưu. `nil` khi chuỗi rỗng (chưa lưu lần nào), hỏng, hoặc do phiên bản app
    /// khác ghi ra mà bản này không hiểu.
    public static func decode(_ text: String) -> SceneState? {
        guard !text.isEmpty else { return nil }
        let data = Data(text.utf8)
        let decoder = JSONDecoder()
        // Đọc số phiên bản trước, rồi mới chọn cách đọc phần còn lại
        struct Header: Decodable { let version: Int }
        guard let header = try? decoder.decode(Header.self, from: data) else { return nil }
        switch header.version {
        case SceneState.currentVersion:
            return try? decoder.decode(SceneState.self, from: data)
        // Khi có phiên bản 2: thêm `case 1:` đọc kiểu cũ rồi đổi sang kiểu mới ở đây.
        default:
            // Bản mới hơn (người dùng cài lại bản app cũ) hoặc số lạ: không đoán, bỏ qua
            return nil
        }
    }

    /// Phần dùng được của trạng thái đã lưu.
    /// - Parameter currentServer: máy chủ đang kết nối (`ServerStore.restorationIdentity`), `nil` = chưa kết nối.
    /// - Returns: `nil` khi không có gì để khôi phục.
    public static func restored(from text: String, currentServer: String?) -> Restored? {
        guard let state = decode(text) else { return nil }
        let tab = AppTab(rawValue: state.tab)
        var jobIDs = state.jobIDs.filter(isValidJobID)
        // Job của máy chủ khác (người dùng đã đổi máy chủ, có khi ở cửa sổ khác) không mở được ở đây
        if state.server == nil || state.server != serverFingerprint(currentServer) {
            jobIDs = []
        }
        if jobIDs.count > maximumPathLength {
            jobIDs = []
        }
        guard tab != nil || !jobIDs.isEmpty else { return nil }
        return Restored(tab: tab, jobIDs: jobIDs)
    }

    /// Id job đọc từ bản lưu có dùng được không: không rỗng, không quá dài, không có ký tự điều khiển.
    static func isValidJobID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= maximumJobIDLength
            && !id.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    /// Chữ tìm kiếm đã lưu, cắt bớt nếu quá dài.
    public static func searchText(_ saved: String) -> String {
        String(saved.prefix(maximumSearchLength))
    }

    // MARK: - Máy chủ

    /// Dấu của máy chủ: chuỗi 16 chữ số hex tính từ địa chỉ (FNV-1a 64 bit).
    ///
    /// Bản lưu của cửa sổ không cần biết địa chỉ máy chủ, chỉ cần biết "có cùng máy chủ không", nên
    /// không ghi địa chỉ nguyên văn. Không dùng `hashValue`: Swift đổi hạt giống của `Hasher` mỗi lần
    /// chạy app, lần mở sau sẽ ra số khác. FNV-1a cho cùng kết quả trên mọi máy, mọi lần chạy.
    /// Đây không phải mã hoá: chỉ để so sánh, không để giấu bí mật (API key không bao giờ nằm ở đây).
    public static func serverFingerprint(_ identity: String?) -> String? {
        guard let identity, !identity.isEmpty else { return nil }
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in identity.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    // MARK: - Job không còn

    /// Lỗi khi tải job đã mở lại có nghĩa là job không còn trên máy chủ (HTTP 404), chứ không phải
    /// mất mạng. Chỉ khi đó mới lặng lẽ bỏ màn chi tiết; mất mạng thì giữ màn lỗi với nút Thử lại.
    public static func isMissingJob(_ error: any Error) -> Bool {
        guard let error = error as? CIError, case .server(let status, _, _) = error else { return false }
        return status == 404 || status == 410
    }

    // MARK: - UI test

    /// Trạng thái đã lưu mà UI test giả lập (`LaunchArgument.savedScene`): `@SceneStorage` chỉ do iOS
    /// ghi và trả lại, test không đặt trước được, nên app dùng chuỗi này thay cho bản iOS giữ.
    public static func fixture(_ fixture: SavedSceneFixture) -> String {
        let demo = serverFingerprint(demoServerIdentity)
        switch fixture {
        case .openJob:
            return encode(SceneState(tab: AppTab.jobs.rawValue, jobIDs: ["j-demo-105"], server: demo))
        case .deletedJob:
            return encode(SceneState(tab: AppTab.jobs.rawValue, jobIDs: ["j-demo-999"], server: demo))
        case .otherServer:
            return encode(SceneState(tab: AppTab.status.rawValue, jobIDs: ["j-demo-105"],
                                     server: serverFingerprint("https://ci.example.com")))
        case .newerVersion:
            return encode(SceneState(version: SceneState.currentVersion + 1, tab: AppTab.status.rawValue,
                                     jobIDs: ["j-demo-105"], server: demo))
        case .corrupted:
            return "{\"version\": 1, \"tab\": "
        }
    }
}

public extension AppRouter {
    /// Trạng thái của cửa sổ lúc này, để lưu.
    /// - Parameter serverIdentity: máy chủ đang kết nối (`ServerStore.restorationIdentity`).
    func sceneState(serverIdentity: String?) -> SceneState {
        SceneState(tab: selectedTab.rawValue,
                   jobIDs: jobsPath.map(\.jobID),
                   server: SceneRestoration.serverFingerprint(serverIdentity))
    }

    /// Mở lại cửa sổ như lần trước. Gọi MỘT lần khi cửa sổ vừa hiện.
    ///
    /// App được mở bằng một link (deep link, thông báo, Spotlight, Handoff) thì link thắng: người dùng
    /// muốn tới chỗ link chỉ, không phải chỗ cũ. Link có thể tới trước hay sau lúc khôi phục, nên kiểm
    /// tra `hasOpenedLink` ở đây; link tới sau thì `open` tự thay trạng thái vừa khôi phục.
    /// - Returns: có khôi phục gì không.
    @discardableResult
    func restore(from text: String, serverIdentity: String?) -> Bool {
        guard !hasOpenedLink,
              let restored = SceneRestoration.restored(from: text, currentServer: serverIdentity)
        else { return false }
        if let tab = restored.tab {
            selectedTab = tab
        }
        if !restored.jobIDs.isEmpty {
            // Chỉ có id: màn chi tiết tự tải job (JobLoaderView), như khi mở từ deep link
            jobsPath = restored.jobIDs.map { .jobID($0) }
            restoredJobIDs = Set(restored.jobIDs)
        }
        return true
    }

    /// Job vừa mở lại không còn trên máy chủ: bỏ màn của nó, về danh sách, không báo lỗi.
    /// Job mở bằng tay hay bằng link thì không bỏ: người dùng cần thấy lỗi.
    /// - Returns: đã bỏ màn của job này.
    @discardableResult
    func discardRestoredJob(id: String) -> Bool {
        guard restoredJobIDs.remove(id) != nil else { return false }
        jobsPath.removeAll { $0.jobID == id }
        return true
    }
}
