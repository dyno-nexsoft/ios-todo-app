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

/// Kho kết nối: chuyển giữa máy chủ demo / chưa kết nối, lưu API key trong Keychain.
/// Mỗi test dùng kho UserDefaults và Keychain riêng, không đụng dữ liệu thật của app.
@MainActor
struct ServerStoreTests {
    private func makeStore() -> ServerStore {
        let name = "test-\(UUID().uuidString)"
        return ServerStore(
            defaults: UserDefaults(suiteName: name)!,
            keychain: KeychainStore(service: name))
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
