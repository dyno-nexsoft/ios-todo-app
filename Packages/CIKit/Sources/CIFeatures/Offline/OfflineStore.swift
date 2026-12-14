import CIModels
import Foundation

// Lớp lưu trữ offline (Bài 15): protocol + bản trong bộ nhớ. Không import SwiftData, nên
// unit test chạy được trên Windows/Linux. Bản SwiftData nằm ở SwiftDataOfflineStore.swift.

/// Nơi lưu job và log để xem khi mất mạng.
///
/// ViewModel và View KHÔNG gọi SwiftData trực tiếp: chúng chỉ biết protocol này, giống như chỉ biết
/// `CIAPI` mà không biết HTTP. Nhờ vậy:
/// - app dùng `SwiftDataOfflineStore` (lưu xuống máy bằng SwiftData)
/// - unit test, Xcode Preview dùng `InMemoryOfflineStore` (chỉ trong bộ nhớ, chạy cả trên Windows)
///
/// `@MainActor`: ViewModel đều chạy trên main thread, và bản SwiftData dùng `mainContext`
/// (cũng gắn `@MainActor`). Model của SwiftData không `Sendable`, nên chúng không bao giờ rời
/// main thread; protocol chỉ trả ra `Job`, `CachedLog`… là các struct `Sendable`.
///
/// Các hàm không ném lỗi: lưu offline hỏng thì app vẫn chạy như chưa có bộ nhớ offline,
/// người dùng không cần biết.
@MainActor
public protocol OfflineStore: AnyObject {
    /// Danh sách job đã lưu của máy chủ `server` (khoá ở `OfflineServerKey`), `nil` nếu chưa có.
    func jobs(server: String) -> CachedJobs?
    /// Thay danh sách đã lưu bằng `jobs` (tối đa `OfflineCachePolicy.maxJobs` job).
    func saveJobs(_ jobs: [Job], server: String, at date: Date)
    func log(jobID: String, server: String) -> CachedLog?
    /// Lưu phần cuối của log, rồi xoá log cũ để chỉ còn `OfflineCachePolicy.maxLogs` log.
    func saveLog(_ text: String, jobID: String, server: String, at date: Date)
    func usage(server: String) -> OfflineUsage
    /// Xoá dữ liệu của một máy chủ (nút "Xoá dữ liệu đã lưu" trong Cài đặt).
    func removeAll(server: String)
    /// Xoá dữ liệu của mọi máy chủ khác `server`. `nil` = xoá hết (ngắt kết nối).
    func removeAll(except server: String?)
}

/// Bộ nhớ offline của MỘT máy chủ: `OfflineStore` + khoá của máy chủ đó.
///
/// `ServerStore` tạo nó theo máy chủ đang kết nối, rồi đưa cho các ViewModel. ViewModel không cần
/// biết khoá là gì, nên không thể đọc nhầm dữ liệu của máy chủ khác.
@MainActor
public struct OfflineCache {
    public let store: any OfflineStore
    public let server: String

    public init(store: any OfflineStore, server: String) {
        self.store = store
        self.server = server
    }

    public func jobs() -> CachedJobs? {
        store.jobs(server: server)
    }

    public func saveJobs(_ jobs: [Job], at date: Date = .now) {
        store.saveJobs(jobs, server: server, at: date)
    }

    public func log(jobID: String) -> CachedLog? {
        store.log(jobID: jobID, server: server)
    }

    public func saveLog(_ text: String, jobID: String, at date: Date = .now) {
        store.saveLog(text, jobID: jobID, server: server, at: date)
    }

    public func usage() -> OfflineUsage {
        store.usage(server: server)
    }

    public func removeAll() {
        store.removeAll(server: server)
    }
}

/// Bộ nhớ offline chỉ nằm trong RAM: cho unit test và Xcode Preview, và để app vẫn chạy
/// khi không mở được cơ sở dữ liệu SwiftData. Cùng giới hạn dung lượng với bản SwiftData.
@MainActor
public final class InMemoryOfflineStore: OfflineStore {
    private var jobLists: [String: CachedJobs] = [:]
    /// Máy chủ → (mã job → log).
    private var logs: [String: [String: CachedLog]] = [:]

    public init() {}

    public func jobs(server: String) -> CachedJobs? {
        jobLists[server]
    }

    public func saveJobs(_ jobs: [Job], server: String, at date: Date) {
        let kept = OfflineCachePolicy.jobsToKeep(jobs)
        jobLists[server] = kept.isEmpty ? nil : CachedJobs(jobs: kept, savedAt: date)
    }

    public func log(jobID: String, server: String) -> CachedLog? {
        logs[server]?[jobID]
    }

    public func saveLog(_ text: String, jobID: String, server: String, at date: Date) {
        let tail = OfflineCachePolicy.logTail(text)
        var serverLogs = logs[server] ?? [:]
        serverLogs[jobID] = CachedLog(text: tail.text, savedAt: date, isTruncated: tail.isTruncated)
        for oldJobID in OfflineCachePolicy.logsToRemove(viewedAt: serverLogs.mapValues(\.savedAt)) {
            serverLogs[oldJobID] = nil
        }
        logs[server] = serverLogs
    }

    public func usage(server: String) -> OfflineUsage {
        let jobs = jobLists[server]?.jobs ?? []
        let serverLogs = logs[server]?.values.map(\.text) ?? []
        let jobBytes = jobs.reduce(0) { $0 + (OfflineCodec.data(for: $1)?.count ?? 0) }
        let logBytes = serverLogs.reduce(0) { $0 + $1.utf8.count }
        return OfflineUsage(jobCount: jobs.count, logCount: serverLogs.count, bytes: jobBytes + logBytes)
    }

    public func removeAll(server: String) {
        jobLists[server] = nil
        logs[server] = nil
    }

    public func removeAll(except server: String?) {
        jobLists = jobLists.filter { $0.key == server }
        logs = logs.filter { $0.key == server }
    }
}
