import CIFeatures
import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

/// Nơi giữ "đang nói chuyện với máy chủ nào": địa chỉ, API key, chứng chỉ đã tin cậy.
///
/// - `@Observable`: View nào đọc thuộc tính của store thì tự vẽ lại khi thuộc tính đó đổi.
/// - `@MainActor`: mọi thay đổi diễn ra trên main thread, an toàn cho UI.
///
/// Mọi màn hình lấy `store.api` để gọi máy chủ. Đây là Dependency Injection: màn hình
/// không tự tạo `HTTPCIClient`, nên thay bằng `DemoCIServer` (demo, UI test, Preview) rất dễ.
@MainActor
@Observable
final class ServerStore {
    enum Connection: Equatable {
        case disconnected
        case demo
        case server(URL)
    }

    private(set) var connection: Connection = .disconnected
    private(set) var api: any CIAPI = UnconfiguredCIAPI()
    /// Log trực tiếp dùng chung cho mọi màn hình của máy chủ đang kết nối (Bài 26): màn chi tiết job và
    /// màn Log cùng xem một job thì chỉ có một vòng hỏi máy chủ. Dựng lại cùng lúc với `api`.
    private(set) var liveLogs = LiveLogHub(api: UnconfiguredCIAPI())
    private(set) var hasAPIKey = false
    /// Dấu vân tay chứng chỉ tự ký người dùng đã đồng ý tin cậy (nếu có).
    private(set) var pinnedFingerprint: String?
    /// Đổi mỗi lần đổi máy chủ hoặc API key. RootView dùng làm `.id(...)` để dựng lại toàn bộ màn hình,
    /// tránh hiển thị job của máy chủ cũ.
    private(set) var connectionID = UUID()

    private let defaults: UserDefaults
    private let keychain: KeychainStore
    /// Bộ nhớ offline (Bài 15), dùng chung cho mọi máy chủ; mỗi máy chủ một ngăn (`offlineCache`).
    private let offlineStore: any OfflineStore

    /// Khoá trong UserDefaults. Đã lưu trên máy người dùng: đổi tên là mất cấu hình cũ.
    private enum Keys {
        static let mode = "server.mode"
        static let url = "server.url"
        static let fingerprint = "server.fingerprint"
    }

    /// Giá trị của `Keys.mode`.
    private enum Mode: String {
        case demo
        case server
    }

    /// Tên mục API key trong Keychain: tiền tố + tên máy chủ (mỗi máy chủ một key).
    private static let apiKeyAccountPrefix = "apiKey."

    init(defaults: UserDefaults, keychain: KeychainStore, offlineStore: any OfflineStore = InMemoryOfflineStore()) {
        self.defaults = defaults
        self.keychain = keychain
        self.offlineStore = offlineStore
        restore()
    }

    var isConnected: Bool { connection != .disconnected }

    /// Máy chủ đang kết nối, để so với bản lưu trạng thái của cửa sổ (Bài 30, SceneRoot). Bản lưu chỉ
    /// giữ dấu của chuỗi này (`SceneRestoration.serverFingerprint`), không giữ địa chỉ hay API key.
    var restorationIdentity: String? {
        switch connection {
        case .disconnected: nil
        case .demo: SceneRestoration.demoServerIdentity
        case .server(let url): url.absoluteString
        }
    }

    /// Địa chỉ để hiển thị trong Cài đặt.
    var serverURL: URL? {
        if case .server(let url) = connection { return url }
        return nil
    }

    /// Bộ nhớ offline của máy chủ đang kết nối: chỉ đọc ghi được dữ liệu của máy chủ này.
    /// `nil` khi chưa kết nối.
    var offlineCache: OfflineCache? {
        offlineKey.map { OfflineCache(store: offlineStore, server: $0) }
    }

    /// Khoá của máy chủ đang kết nối trong bộ nhớ offline (demo có ngăn riêng).
    private var offlineKey: String? {
        switch connection {
        case .disconnected: nil
        case .demo: OfflineServerKey.demo
        case .server(let url): OfflineServerKey.server(url)
        }
    }

    // MARK: - Kết nối

    /// Thử kết nối tới `input` (người dùng gõ). Thành công thì lưu lại và chuyển sang máy chủ đó.
    ///
    /// - Parameter fingerprint: dấu vân tay người dùng vừa đồng ý tin cậy (sau lỗi `untrustedCertificate`).
    /// - Throws: `CIError` để màn hình Kết nối hiển thị, hoặc hỏi người dùng có tin cậy chứng chỉ không.
    @discardableResult
    func connect(to input: String, trusting fingerprint: String? = nil) async throws -> ServerHealth {
        guard let url = ServerAddress.normalize(input) else { throw CIError.invalidServerURL }

        // Cùng máy chủ cũ thì dùng lại dấu vân tay đã lưu.
        let pin = fingerprint ?? (serverURL?.host() == url.host() ? pinnedFingerprint : nil)
        let client = HTTPCIClient(baseURL: url, apiKey: keychain.read(Self.keyAccount(for: url)), pinnedFingerprint: pin)
        let health = try await client.health()   // lỗi thì dừng ở đây, không lưu gì

        defaults.set(Mode.server.rawValue, forKey: Keys.mode)
        defaults.set(url.absoluteString, forKey: Keys.url)
        defaults.set(pin, forKey: Keys.fingerprint)
        restore()
        discardOtherServersOfflineData()
        return health
    }

    /// Dùng máy chủ giả lập: xem thử app mà không cần máy chủ thật.
    func useDemo() {
        defaults.set(Mode.demo.rawValue, forKey: Keys.mode)
        defaults.removeObject(forKey: Keys.url)
        defaults.removeObject(forKey: Keys.fingerprint)
        restore()
        discardOtherServersOfflineData()
    }

    /// Ngắt kết nối, quay về màn hình Kết nối. API key vẫn giữ trong Keychain cho lần sau,
    /// còn job và log đã lưu thì xoá (xem `discardOtherServersOfflineData`).
    func disconnect() {
        defaults.removeObject(forKey: Keys.mode)
        defaults.removeObject(forKey: Keys.url)
        defaults.removeObject(forKey: Keys.fingerprint)
        restore()
        discardOtherServersOfflineData()
    }

    // MARK: - API key

    func saveAPIKey(_ key: String) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try keychain.save(trimmed, for: keyAccount)
        rebuildClient()
    }

    func deleteAPIKey() {
        keychain.delete(keyAccount)
        rebuildClient()
    }

    // MARK: - Nội bộ

    /// Vừa đổi máy chủ hoặc ngắt kết nối: xoá job và log đã lưu của máy chủ cũ.
    ///
    /// Không gọi trong `restore()`: lúc khởi động, UI test dựng store với UserDefaults trống
    /// (chưa kết nối) rồi mới chọn demo, xoá ở đó thì mất dữ liệu test cần giữ qua lần mở app.
    private func discardOtherServersOfflineData() {
        offlineStore.removeAll(except: offlineKey)
    }

    /// Mỗi máy chủ một API key riêng, lưu theo tên máy.
    private static func keyAccount(for url: URL?) -> String {
        apiKeyAccountPrefix + (url?.host() ?? Mode.demo.rawValue)
    }

    private var keyAccount: String { Self.keyAccount(for: serverURL) }

    /// Đọc lại cấu hình đã lưu rồi dựng client tương ứng.
    private func restore() {
        switch defaults.string(forKey: Keys.mode).flatMap(Mode.init(rawValue:)) {
        case .demo:
            connection = .demo
        case .server:
            if let text = defaults.string(forKey: Keys.url), let url = URL(string: text) {
                connection = .server(url)
            } else {
                connection = .disconnected
            }
        case nil:
            connection = .disconnected
        }
        pinnedFingerprint = defaults.string(forKey: Keys.fingerprint)
        rebuildClient()
    }

    private func rebuildClient() {
        let apiKey = keychain.read(keyAccount)
        hasAPIKey = apiKey != nil
        switch connection {
        case .disconnected:
            api = UnconfiguredCIAPI()
        case .demo:
            api = DemoCIServer.shared
        case .server(let url):
            api = HTTPCIClient(baseURL: url, apiKey: apiKey, pinnedFingerprint: pinnedFingerprint)
        }
        liveLogs = LiveLogHub(api: api)
        // Client mới (máy chủ mới hoặc API key mới) → các màn hình dựng lại với client này.
        connectionID = UUID()
    }
}

extension ServerStore {
    /// Lựa chọn đã lưu có phải máy chủ giả lập không. App Intents (CIAppIntents.swift) đọc mà
    /// không cần dựng cả store: demo thì hỏi thẳng `DemoCIServer`, không thì đọc bản tóm tắt.
    static func savedConnectionIsDemo(defaults: UserDefaults = .standard) -> Bool {
        defaults.string(forKey: Keys.mode) == Mode.demo.rawValue
    }

    /// Tạo store lúc app khởi động, đọc tham số dòng lệnh của UI test:
    /// - `LaunchArgument.uiTesting`: dùng kho UserDefaults và Keychain riêng, xoá sạch mỗi lần mở app
    /// - `LaunchArgument.demo`: kết nối sẵn máy chủ giả lập
    /// - `LaunchArgument.offlineStore`: bộ nhớ offline trên đĩa thay vì trong RAM
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> ServerStore {
        // Bộ nhớ offline: lưu xuống máy, hoặc chỉ trong RAM khi UI test (xem `SwiftDataOfflineStore.forLaunch`)
        let offlineStore = SwiftDataOfflineStore.forLaunch(arguments: arguments)
        guard arguments.contains(LaunchArgument.uiTesting) else {
            return ServerStore(
                defaults: .standard,
                keychain: KeychainStore(service: AppConfig.keychainService),
                offlineStore: offlineStore
            )
        }
        let suite = AppConfig.uiTestDefaultsSuite
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        // Cài đặt lưu bằng @AppStorage nằm ở UserDefaults.standard: xoá khoá các công tắc (thông báo,
        // Live Activity, khoá Face ID, báo cáo lỗi) để test nào bật chúng cũng không làm thay đổi các test sau.
        UserDefaults.standard.removeObject(forKey: JobNotifier.enabledKey)
        UserDefaults.standard.removeObject(forKey: BuildActivityAttributes.enabledKey)
        UserDefaults.standard.removeObject(forKey: AppLock.enabledKey)
        // "Lần thấy" job của lần chạy nền (Bài 23): mỗi test bắt đầu như lần đầu mở app
        SeenJobsStore.standard.clear()
        // Công tắc "Gửi báo cáo lỗi ẩn danh" (Bài 20). UI test không bật Firebase, nhưng test bấm
        // công tắc thì vẫn ghi khoá này: xoá để test sau luôn thấy giá trị mặc định.
        UserDefaults.standard.removeObject(forKey: TelemetryConsent.enabledKey)
        let keychain = KeychainStore(service: AppConfig.uiTestKeychainService)
        keychain.delete(keyAccount(for: nil))

        let store = ServerStore(defaults: defaults, keychain: keychain, offlineStore: offlineStore)
        if arguments.contains(LaunchArgument.demo) {
            store.useDemo()
        }
        return store
    }
}
