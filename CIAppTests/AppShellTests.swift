import CINetworking
import CIShared
import SwiftUI
import Testing
@testable import CIApp

struct AppAppearanceTests {
    @Test func mapsToColorScheme() {
        #expect(AppAppearance.system.colorScheme == nil)
        #expect(AppAppearance.light.colorScheme == .light)
        #expect(AppAppearance.dark.colorScheme == .dark)
    }

    /// rawValue đã lưu trong UserDefaults của người dùng.
    /// Test này "khoá" chúng lại: lỡ đổi tên là CI báo đỏ ngay.
    @Test func rawValuesAreStable() {
        #expect(AppAppearance.allCases.map(\.rawValue) == ["system", "light", "dark"])
    }
}

/// Tham số khởi động phải khớp với khoá mà app thật sự đọc.
struct LaunchArgumentTests {
    @Test func appearanceMatchesStorageKey() {
        #expect(LaunchArgument.appearance == "-" + AppAppearance.storageKey)
    }

    @Test func tabArgumentMatchesDefaultsKey() {
        #expect(LaunchArgument.tab == "-" + LaunchArgument.tabDefaultsKey)
        #expect(AppTab(rawValue: AppTab.build.rawValue) == .build)
    }

    /// Tên Keychain đã lưu trên máy người dùng: đổi là mất API key. Test "khoá" nó lại.
    @Test func keychainServiceIsStable() {
        #expect(AppConfig.keychainService == "ciapp.api-keys")
        #expect(AppConfig.uiTestKeychainService != AppConfig.keychainService)
    }
}

struct AppInfoTests {
    @Test func formatsVersionAndBuild() {
        #expect(AppInfo.format(short: "1.2.0", build: "45") == "1.2.0 (45)")
    }

    @Test func handlesMissingValues() {
        #expect(AppInfo.format(short: nil, build: nil) == "? (?)")
    }

    @Test func readsVersionFromProjectSettings() {
        // MARKETING_VERSION và CURRENT_PROJECT_VERSION trong project.yml
        #expect(AppInfo.versionString() == "2.0.0 (1)")
    }
}

/// Bundle ID và các tên trong Info.plist đã build khớp `AppIdentifiers` (Xcode thay `$(APP_BUNDLE_ID)` khi build).
struct AppIdentifiersBuildTests {
    @Test func bundleIDMatchesAppIdentifiers() {
        #expect(Bundle.main.bundleIdentifier == AppIdentifiers.app)
    }

    /// Info.plist viết `$(APP_BUNDLE_ID).deeplink`: bản đã build phải là chuỗi thật, không còn `$(…)`.
    @Test func infoPlistExpandsBuildSettings() throws {
        let types = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        #expect(types.first?["CFBundleURLName"] as? String == AppIdentifiers.app + ".deeplink")
    }
}

/// Kho kết nối: chuyển giữa máy chủ demo / chưa kết nối, lưu API key trong Keychain.
/// Mỗi test dùng kho UserDefaults và Keychain riêng, không đụng dữ liệu thật của app.
@MainActor
struct ServerStoreTests {
    private func makeStore() -> ServerStore {
        let name = "test-\(UUID().uuidString)"
        return ServerStore(
            defaults: UserDefaults(suiteName: name)!,
            keychain: KeychainStore(service: name)
        )
    }

    @Test func startsDisconnected() {
        let store = makeStore()
        #expect(store.connection == .disconnected)
        #expect(!store.isConnected)
    }

    @Test func demoUsesSimulatedServer() {
        let store = makeStore()
        store.useDemo()
        #expect(store.connection == .demo)
        #expect(store.api is DemoCIServer)

        store.disconnect()
        #expect(store.connection == .disconnected)
    }

    @Test func savesAndDeletesAPIKey() throws {
        let store = makeStore()
        store.useDemo()
        let before = store.connectionID

        try store.saveAPIKey("  secret  ")
        #expect(store.hasAPIKey)
        // API key mới → client mới → các màn hình dựng lại
        #expect(store.connectionID != before)

        store.deleteAPIKey()
        #expect(!store.hasAPIKey)
    }

    @Test func rejectsInvalidAddress() async {
        let store = makeStore()
        await #expect(throws: CIError.invalidServerURL) {
            try await store.connect(to: "không phải địa chỉ")
        }
        #expect(store.connection == .disconnected)
    }

    /// App Intents đọc lựa chọn đã lưu mà không dựng store (CIAppIntents.swift).
    @Test func reportsSavedDemoConnection() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let store = ServerStore(defaults: defaults, keychain: KeychainStore(service: name))
        #expect(!ServerStore.savedConnectionIsDemo(defaults: defaults))

        store.useDemo()
        #expect(ServerStore.savedConnectionIsDemo(defaults: defaults))

        store.disconnect()
        #expect(!ServerStore.savedConnectionIsDemo(defaults: defaults))
    }
}

/// Widget extension (Bài 11) phải được nhúng vào app: CIApp.app/PlugIns/CIAppWidget.appex.
/// Test host là app, nên `Bundle.main` chính là CIApp.app đã build.
struct WidgetExtensionTests {
    private func widgetBundle() throws -> Bundle {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        return try #require(Bundle(url: plugIns.appendingPathComponent("CIAppWidget.appex")),
                            "Không thấy CIAppWidget.appex trong app: extension chưa được nhúng?")
    }

    @Test func isEmbeddedAsWidgetExtension() throws {
        let bundle = try widgetBundle()
        #expect(bundle.bundleIdentifier == AppIdentifiers.widget)
        let ext = try #require(bundle.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(ext["NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension")
    }

    /// Extension dùng chung String Catalog với app: chữ trên widget có bản tiếng Anh.
    @Test func shipsEnglishStrings() throws {
        let bundle = try widgetBundle()
        let path = try #require(bundle.path(forResource: "en", ofType: "lproj"))
        let english = try #require(Bundle(path: path))
        #expect(english.localizedString(forKey: "Chưa có dữ liệu", value: nil, table: nil) == "No data yet")
    }

    /// Phiên bản của extension phải trùng của app, nếu không Xcode cảnh báo và App Store từ chối.
    @Test func versionMatchesApp() throws {
        let bundle = try widgetBundle()
        #expect(AppInfo.versionString(bundle: bundle) == AppInfo.versionString())
    }
}

struct KeychainStoreTests {
    @Test func savesUpdatesAndDeletes() throws {
        let keychain = KeychainStore(service: "test-\(UUID().uuidString)")
        #expect(keychain.read("key") == nil)

        try keychain.save("first", for: "key")
        #expect(keychain.read("key") == "first")

        try keychain.save("second", for: "key")   // lưu lần hai = cập nhật, không lỗi "đã tồn tại"
        #expect(keychain.read("key") == "second")

        keychain.delete("key")
        #expect(keychain.read("key") == nil)
    }
}
