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
    private(set) var hasAPIKey = false
    /// Dấu vân tay chứng chỉ tự ký người dùng đã đồng ý tin cậy (nếu có).
    private(set) var pinnedFingerprint: String?
    /// Đổi mỗi lần đổi máy chủ hoặc API key. RootView dùng làm `.id(...)` để dựng lại toàn bộ màn hình,
    /// tránh hiển thị job của máy chủ cũ.
    private(set) var connectionID = UUID()

    private let defaults: UserDefaults
    private let keychain: KeychainStore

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

    init(defaults: UserDefaults, keychain: KeychainStore) {
        self.defaults = defaults
        self.keychain = keychain
        restore()
    }

    var isConnected: Bool { connection != .disconnected }

    /// Địa chỉ để hiển thị trong Cài đặt.
    var serverURL: URL? {
        if case .server(let url) = connection { return url }
        return nil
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
        return health
    }

    /// Dùng máy chủ giả lập: xem thử app mà không cần máy chủ thật.
    func useDemo() {
        defaults.set(Mode.demo.rawValue, forKey: Keys.mode)
        defaults.removeObject(forKey: Keys.url)
        defaults.removeObject(forKey: Keys.fingerprint)
        restore()
    }

    /// Ngắt kết nối, quay về màn hình Kết nối. API key vẫn giữ trong Keychain cho lần sau.
    func disconnect() {
        defaults.removeObject(forKey: Keys.mode)
        defaults.removeObject(forKey: Keys.url)
        defaults.removeObject(forKey: Keys.fingerprint)
        restore()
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
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> ServerStore {
        guard arguments.contains(LaunchArgument.uiTesting) else {
            return ServerStore(
                defaults: .standard,
                keychain: KeychainStore(service: AppConfig.keychainService))
        }
        let suite = AppConfig.uiTestDefaultsSuite
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        // Cài đặt lưu bằng @AppStorage nằm ở UserDefaults.standard: xoá khoá các công tắc (thông báo,
        // Live Activity, khoá Face ID) để test nào bật chúng cũng không làm thay đổi các test sau.
        UserDefaults.standard.removeObject(forKey: JobNotifier.enabledKey)
        UserDefaults.standard.removeObject(forKey: BuildActivityAttributes.enabledKey)
        UserDefaults.standard.removeObject(forKey: AppLock.enabledKey)
        let keychain = KeychainStore(service: AppConfig.uiTestKeychainService)
        keychain.delete(keyAccount(for: nil))

        let store = ServerStore(defaults: defaults, keychain: keychain)
        if arguments.contains(LaunchArgument.demo) {
            store.useDemo()
        }
        return store
    }
}
