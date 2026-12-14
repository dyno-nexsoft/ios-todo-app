import CIFeatures
import CIModels
import CINetworking
import CIShared
import Foundation
import SwiftData
import Testing
@testable import CIApp

// Bản SwiftData của bộ nhớ offline (Bài 15). Chỉ chạy trên CI macOS: SwiftData chỉ có trên nền tảng
// Apple. Các bài kiểm tra chung (`OfflineStoreContract`) nằm ở Packages/CIKit/Tests/CIFeaturesTests/
// OfflineStoreContract.swift, project.yml thêm riêng file đó vào target này.

/// Mỗi test một cơ sở dữ liệu trong RAM (`isStoredInMemoryOnly`): nhanh, không để lại file,
/// không ảnh hưởng nhau. `.serialized`: tạo lần lượt từng container cho chắc.
@MainActor
@Suite(.serialized)
struct OfflineSwiftDataTests {
    private func makeStore() throws -> SwiftDataOfflineStore {
        try #require(SwiftDataOfflineStore.inMemory())
    }

    @Test func savesJobsInOrder() throws { try OfflineStoreContract.savesJobsInOrder(makeStore()) }
    @Test func limitsJobCount() throws { try OfflineStoreContract.limitsJobCount(makeStore()) }
    @Test func keepsServersApart() throws { try OfflineStoreContract.keepsServersApart(makeStore()) }
    @Test func keepsNewestLogs() throws { try OfflineStoreContract.keepsNewestLogs(makeStore()) }
    @Test func keepsTailOfLongLog() throws { try OfflineStoreContract.keepsTailOfLongLog(makeStore()) }
    @Test func reportsUsageAndRemovesData() throws { try OfflineStoreContract.reportsUsageAndRemovesData(makeStore()) }

    /// Mỗi job là một dòng trong bảng `CachedJobRecord`, đúng thứ tự, đúng máy chủ.
    @Test func storesOneRecordPerJob() throws {
        let store = try makeStore()
        store.saveJobs(DemoCIServer.sampleJobs(now: .now), server: OfflineServerKey.demo, at: .now)

        let context = store.container.mainContext
        let records = try context.fetch(FetchDescriptor<CachedJobRecord>(
            predicate: nil, sortBy: [SortDescriptor(\CachedJobRecord.position)]
        ))
        #expect(records.count == DemoCIServer.sampleJobs(now: .now).count)
        #expect(records.map(\.position) == Array(0..<records.count))
        #expect(records.allSatisfy { $0.server == OfflineServerKey.demo })
        #expect(try context.fetchCount(FetchDescriptor<CachedLogRecord>(predicate: nil, sortBy: [])) == 0)
    }

    /// UI test mở app với `LaunchArgument.uiTesting`: bộ nhớ chỉ trong RAM, mỗi lần mở app là trống.
    @Test func uiTestingUsesEmptyInMemoryStore() throws {
        let store = SwiftDataOfflineStore.forLaunch(arguments: [LaunchArgument.uiTesting])
        let swiftData = try #require(store as? SwiftDataOfflineStore)
        // Tính trước rồi mới #expect: #expect tách lời gọi ngoài cùng `a.allSatisfy(b)` thành closure
        // `{ $0.allSatisfy($1) }`, mà `allSatisfy` là `rethrows` nên Swift báo "call can throw" khi đối số là
        // key path (CI run 49369009391).
        let allInMemory = swiftData.container.configurations.allSatisfy(\.isStoredInMemoryOnly)
        #expect(allInMemory)
        #expect(store.jobs(server: OfflineServerKey.demo) == nil)
    }

    /// Kết nối máy chủ khác hoặc ngắt kết nối thì xoá dữ liệu của máy chủ cũ.
    @Test func serverStoreDiscardsOldServerData() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let oldServer = try OfflineServerKey.server(#require(URL(string: "https://old.local")))
        let offline = try makeStore()
        let store = ServerStore(defaults: defaults, keychain: KeychainStore(service: name), offlineStore: offline)
        offline.saveJobs([Job(id: "j-old", state: .failed)], server: oldServer, at: .now)

        store.useDemo()
        #expect(store.offlineCache?.server == OfflineServerKey.demo)
        store.offlineCache?.saveJobs([Job(id: "j-demo", state: .running)])
        #expect(offline.jobs(server: oldServer) == nil)
        #expect(offline.jobs(server: OfflineServerKey.demo)?.jobs.map(\.id) == ["j-demo"])

        store.disconnect()
        #expect(store.offlineCache?.server == nil)
        #expect(offline.jobs(server: OfflineServerKey.demo) == nil)
    }
}
