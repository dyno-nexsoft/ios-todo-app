import CIFeatures
import CIModels
import CIShared
import Foundation
import os
import SwiftData

// Bản SwiftData của `OfflineStore` (Bài 15). Chỉ biên dịch được trên nền tảng Apple, nên nằm trong
// target app; logic chọn job, cắt log nằm ở OfflineCachePolicy.swift (module CIFeatures).

/// Nhật ký lỗi của bộ nhớ offline (xem bằng Console.app hoặc `log stream` trên Simulator).
let offlineLog = Logger(subsystem: AppIdentifiers.logSubsystem, category: "offline")

/// Một job đã lưu. `@Model` biến class thành một "bảng" trong cơ sở dữ liệu: mỗi thuộc tính
/// lưu trữ là một cột, mỗi object là một dòng. SwiftData tự sinh phần đọc/ghi.
///
/// Model của SwiftData là `class` và KHÔNG `Sendable`: chỉ dùng trong `SwiftDataOfflineStore`
/// (trên main thread), rồi đổi sang struct `Job` khi trả ra ngoài.
@Model
final class CachedJobRecord {
    /// Khoá của máy chủ (`OfflineServerKey`).
    var server: String
    var jobID: String
    /// Vị trí trong danh sách (0 = mới nhất), để đọc ra đúng thứ tự đã lưu.
    var position: Int
    /// Cả `Job` dạng JSON (xem `OfflineCodec`).
    var payload: Data
    var savedAt: Date

    init(server: String, jobID: String, position: Int, payload: Data, savedAt: Date) {
        self.server = server
        self.jobID = jobID
        self.position = position
        self.payload = payload
        self.savedAt = savedAt
    }
}

/// Phần cuối log của một job đã xem.
@Model
final class CachedLogRecord {
    var server: String
    var jobID: String
    var text: String
    var isTruncated: Bool
    var savedAt: Date

    init(server: String, jobID: String, text: String, isTruncated: Bool, savedAt: Date) {
        self.server = server
        self.jobID = jobID
        self.text = text
        self.isTruncated = isTruncated
        self.savedAt = savedAt
    }
}

/// Lưu job và log bằng SwiftData.
///
/// Dùng `container.mainContext` (gắn `@MainActor`) cho mọi thao tác. Dữ liệu nhỏ (tối đa 100 job
/// và 10 log, mỗi log 64 KB) nên đọc ghi trên main thread vẫn nhanh. Dữ liệu lớn hơn thì nên chuyển
/// sang một `@ModelActor` chạy nền (xem docs/bai-15-swiftdata-offline.md).
@MainActor
final class SwiftDataOfflineStore: OfflineStore {
    let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    init(container: ModelContainer) {
        self.container = container
    }

    // MARK: - Job

    func jobs(server: String) -> CachedJobs? {
        let records = fetchJobRecords(server: server)
        guard let first = records.first else { return nil }
        return CachedJobs(jobs: records.compactMap { OfflineCodec.job(from: $0.payload) }, savedAt: first.savedAt)
    }

    func saveJobs(_ jobs: [Job], server: String, at date: Date) {
        // Thay cả danh sách: xoá bản cũ của máy chủ này rồi chèn bản mới.
        for record in fetchJobRecords(server: server) {
            context.delete(record)
        }
        for (position, job) in OfflineCachePolicy.jobsToKeep(jobs).enumerated() {
            guard let payload = OfflineCodec.data(for: job) else { continue }
            context.insert(CachedJobRecord(server: server, jobID: job.id, position: position,
                                           payload: payload, savedAt: date))
        }
        save("lưu job")
    }

    // MARK: - Log

    func log(jobID: String, server: String) -> CachedLog? {
        fetchLogRecords(server: server)
            .first { $0.jobID == jobID }
            .map { CachedLog(text: $0.text, savedAt: $0.savedAt, isTruncated: $0.isTruncated) }
    }

    func saveLog(_ text: String, jobID: String, server: String, at date: Date) {
        let tail = OfflineCachePolicy.logTail(text)
        var records = fetchLogRecords(server: server)
        if let existing = records.first(where: { $0.jobID == jobID }) {
            existing.text = tail.text
            existing.isTruncated = tail.isTruncated
            existing.savedAt = date
        } else {
            let record = CachedLogRecord(server: server, jobID: jobID, text: tail.text,
                                         isTruncated: tail.isTruncated, savedAt: date)
            context.insert(record)
            records.append(record)
        }
        // Chỉ giữ log của `maxLogs` job xem gần nhất
        let viewedAt = Dictionary(records.map { ($0.jobID, $0.savedAt) }) { first, _ in first }
        let removed = Set(OfflineCachePolicy.logsToRemove(viewedAt: viewedAt))
        for record in records where removed.contains(record.jobID) {
            context.delete(record)
        }
        save("lưu log")
    }

    // MARK: - Dung lượng, xoá

    func usage(server: String) -> OfflineUsage {
        let jobs = fetchJobRecords(server: server)
        let logs = fetchLogRecords(server: server)
        let bytes = jobs.reduce(0) { $0 + $1.payload.count } + logs.reduce(0) { $0 + $1.text.utf8.count }
        return OfflineUsage(jobCount: jobs.count, logCount: logs.count, bytes: bytes)
    }

    func removeAll(server: String) {
        for record in fetchJobRecords(server: server) {
            context.delete(record)
        }
        for record in fetchLogRecords(server: server) {
            context.delete(record)
        }
        save("xoá dữ liệu của một máy chủ")
    }

    func removeAll(except server: String?) {
        let jobs = fetch(FetchDescriptor<CachedJobRecord>(predicate: nil, sortBy: []))
        for record in jobs where record.server != server {
            context.delete(record)
        }
        let logs = fetch(FetchDescriptor<CachedLogRecord>(predicate: nil, sortBy: []))
        for record in logs where record.server != server {
            context.delete(record)
        }
        save("xoá dữ liệu của máy chủ cũ")
    }

    // MARK: - Nội bộ

    private func fetchJobRecords(server: String) -> [CachedJobRecord] {
        // `#Predicate` được dịch thành câu truy vấn SQL: chỉ lấy dòng của máy chủ này.
        // Giá trị đưa vào predicate phải là biến cục bộ (ở đây là tham số `server`).
        fetch(FetchDescriptor<CachedJobRecord>(
            predicate: #Predicate<CachedJobRecord> { $0.server == server },
            sortBy: [SortDescriptor(\CachedJobRecord.position)]
        ))
    }

    private func fetchLogRecords(server: String) -> [CachedLogRecord] {
        fetch(FetchDescriptor<CachedLogRecord>(
            predicate: #Predicate<CachedLogRecord> { $0.server == server },
            sortBy: [SortDescriptor(\CachedLogRecord.savedAt, order: .reverse)]
        ))
    }

    private func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) -> [T] {
        do {
            return try context.fetch(descriptor)
        } catch {
            offlineLog.error("Không đọc được bộ nhớ offline: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// `mainContext` tự lưu sau một lúc (autosave), nhưng lưu ngay để app bị tắt đột ngột
    /// cũng không mất dữ liệu vừa ghi.
    private func save(_ action: String) {
        do {
            try context.save()
        } catch {
            offlineLog.error("Không \(action, privacy: .public) được: \(error.localizedDescription, privacy: .public)")
            context.rollback()
        }
    }
}

// MARK: - Tạo container lúc khởi động

extension SwiftDataOfflineStore {
    /// Tên file cơ sở dữ liệu (trong thư mục Application Support của app).
    static let storeName = "OfflineCache"
    /// UI test dùng file riêng, không đụng dữ liệu thật (xem `LaunchArgument.offlineStore`).
    static let uiTestStoreName = "OfflineCache-UITesting"

    /// Tạo bộ nhớ offline lúc app khởi động, đọc tham số của UI test:
    /// - bình thường: lưu xuống máy
    /// - `LaunchArgument.uiTesting`: chỉ trong bộ nhớ (`isStoredInMemoryOnly`), mỗi lần mở app là trống,
    ///   nên các test không ảnh hưởng nhau
    /// - thêm `LaunchArgument.offlineStore` `fresh`/`reuse`: file riêng của UI test, để test
    ///   "đóng app rồi mở lại" (dữ liệu trong bộ nhớ thì mất khi đóng app)
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> any OfflineStore {
        guard arguments.contains(LaunchArgument.uiTesting) else {
            return onDisk(named: storeName) ?? InMemoryOfflineStore()
        }
        switch LaunchArgument.value(after: LaunchArgument.offlineStore, in: arguments).flatMap(OfflineStoreMode.init(rawValue:)) {
        case .fresh:
            let store = onDisk(named: uiTestStoreName)
            store?.removeAll(except: nil)
            return store ?? InMemoryOfflineStore()
        case .reuse:
            return onDisk(named: uiTestStoreName) ?? InMemoryOfflineStore()
        case nil:
            return inMemory() ?? InMemoryOfflineStore()
        }
    }

    /// Cơ sở dữ liệu chỉ nằm trong RAM (UI test, unit test).
    static func inMemory() -> SwiftDataOfflineStore? {
        makeStore(ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// Cơ sở dữ liệu trên máy.
    ///
    /// `groupContainer: .none`: mặc định (`.automatic`) SwiftData đặt file vào App Group đầu tiên
    /// của app (Bài 11 có App Group cho widget). Widget không cần job đã lưu, nên để file trong
    /// thư mục riêng của app. `cloudKitDatabase: .none`: không đồng bộ iCloud.
    static func onDisk(named name: String) -> SwiftDataOfflineStore? {
        let configuration = ModelConfiguration(name, isStoredInMemoryOnly: false,
                                               groupContainer: .none, cloudKitDatabase: .none)
        if let store = makeStore(configuration) {
            return store
        }
        // Không mở được (file hỏng, hoặc model đổi mà không có cách chuyển đổi): đây chỉ là bản sao,
        // xoá đi rồi tạo lại, lần mở app sau tải lại từ máy chủ.
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: configuration.url.path + suffix))
        }
        return makeStore(configuration)
    }

    private static func makeStore(_ configuration: ModelConfiguration) -> SwiftDataOfflineStore? {
        do {
            let container = try ModelContainer(for: CachedJobRecord.self, CachedLogRecord.self,
                                               configurations: configuration)
            return SwiftDataOfflineStore(container: container)
        } catch {
            offlineLog.error("Không mở được bộ nhớ offline: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
