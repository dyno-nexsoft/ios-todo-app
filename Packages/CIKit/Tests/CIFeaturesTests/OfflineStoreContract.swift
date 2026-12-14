import CIFeatures
import CIModels
import CINetworking
import Foundation
import Testing

// Dùng chung cho hai target test: CIFeaturesTests (bản trong bộ nhớ, OfflineCacheTests.swift, chạy cả trên
// Windows) và CIAppTests của Xcode (bản SwiftData, OfflineSwiftDataTests.swift, chỉ trên CI macOS; project.yml
// thêm riêng file này vào target đó). Vì CIAppTests không `@testable import` các module, file này chỉ
// dùng phần `public` của chúng.

/// Ngày cố định để so sánh chính xác (`Date.now` mỗi lần gọi một khác).
func day(_ minutes: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: 800_000_000 + minutes * 60)
}

func makeJobs(_ count: Int, prefix: String = "j") -> [Job] {
    (0..<count).map { Job(id: "\(prefix)-\($0)", state: .succeeded) }
}

// MARK: - Khoá theo máy chủ

/// Những điều mọi bản `OfflineStore` phải làm đúng. Bản trong bộ nhớ chạy ở đây (cả trên Windows),
/// bản SwiftData chạy cùng các hàm này ở OfflineSwiftDataTests.swift (chỉ trên CI macOS).
@MainActor
enum OfflineStoreContract {
    static let serverA = "server:https://a.local"
    static let serverB = "server:https://b.local"

    static func savesJobsInOrder(_ store: any OfflineStore) {
        #expect(store.jobs(server: serverA) == nil)
        let jobs = DemoCIServer.sampleJobs(now: day(0))
        store.saveJobs(jobs, server: serverA, at: day(1))
        #expect(store.jobs(server: serverA) == CachedJobs(jobs: jobs, savedAt: day(1)))

        // Lưu lại thì thay cả danh sách
        store.saveJobs(Array(jobs.prefix(2)), server: serverA, at: day(2))
        #expect(store.jobs(server: serverA) == CachedJobs(jobs: Array(jobs.prefix(2)), savedAt: day(2)))
    }

    static func limitsJobCount(_ store: any OfflineStore) {
        store.saveJobs(makeJobs(150), server: serverA, at: day(1))
        let saved = store.jobs(server: serverA)?.jobs ?? []
        #expect(saved.map(\.id) == makeJobs(OfflineCachePolicy.maxJobs).map(\.id))
    }

    /// Mỗi máy chủ một ngăn: không bao giờ đọc thấy job hay log của máy chủ khác.
    static func keepsServersApart(_ store: any OfflineStore) {
        store.saveJobs(makeJobs(2, prefix: "a"), server: serverA, at: day(1))
        store.saveJobs(makeJobs(3, prefix: "b"), server: serverB, at: day(1))
        store.saveLog("log của A", jobID: "a-0", server: serverA, at: day(1))

        #expect(store.jobs(server: serverA)?.jobs.map(\.id) == ["a-0", "a-1"])
        #expect(store.jobs(server: serverB)?.jobs.map(\.id) == ["b-0", "b-1", "b-2"])
        #expect(store.log(jobID: "a-0", server: serverB) == nil)
        #expect(store.jobs(server: OfflineServerKey.demo) == nil)
    }

    static func keepsNewestLogs(_ store: any OfflineStore) {
        let count = OfflineCachePolicy.maxLogs + 2
        for index in 0..<count {
            store.saveLog("log \(index)", jobID: "j-\(index)", server: serverA, at: day(Double(index)))
        }
        // Xem lại log cũ nhất: nó thành mới nhất, không bị xoá
        store.saveLog("log 0 mới", jobID: "j-0", server: serverA, at: day(Double(count)))

        #expect(store.log(jobID: "j-0", server: serverA)?.text == "log 0 mới")
        #expect(store.log(jobID: "j-1", server: serverA) == nil)
        #expect(store.log(jobID: "j-2", server: serverA) == nil)
        #expect(store.log(jobID: "j-3", server: serverA)?.text == "log 3")
        #expect(store.usage(server: serverA).logCount == OfflineCachePolicy.maxLogs)
    }

    static func keepsTailOfLongLog(_ store: any OfflineStore) {
        let text = (1...20_000).map { "line \($0)" }.joined(separator: "\n")
        store.saveLog(text, jobID: "j-1", server: serverA, at: day(1))
        let saved = store.log(jobID: "j-1", server: serverA)
        #expect(saved?.isTruncated == true)
        #expect(saved?.text.hasSuffix("line 20000") == true)
        #expect((saved?.text.utf8.count ?? .max) <= OfflineCachePolicy.maxLogBytes)
        #expect(saved?.savedAt == day(1))
    }

    static func reportsUsageAndRemovesData(_ store: any OfflineStore) {
        #expect(store.usage(server: serverA) == OfflineUsage())
        store.saveJobs(makeJobs(4, prefix: "a"), server: serverA, at: day(1))
        store.saveLog("12345", jobID: "a-0", server: serverA, at: day(1))
        store.saveJobs(makeJobs(1, prefix: "b"), server: serverB, at: day(1))

        let usage = store.usage(server: serverA)
        #expect(usage.jobCount == 4)
        #expect(usage.logCount == 1)
        #expect(usage.bytes > 5)

        // Nút "Xoá dữ liệu đã lưu": chỉ xoá máy chủ đang xem
        store.removeAll(server: serverA)
        #expect(store.usage(server: serverA) == OfflineUsage())
        #expect(store.jobs(server: serverB) != nil)

        // Đổi máy chủ: xoá hết trừ máy chủ mới; ngắt kết nối: xoá hết
        store.saveJobs(makeJobs(1, prefix: "a"), server: serverA, at: day(2))
        store.removeAll(except: serverA)
        #expect(store.jobs(server: serverA) != nil)
        #expect(store.jobs(server: serverB) == nil)
        store.removeAll(except: nil)
        #expect(store.jobs(server: serverA) == nil)
    }
}
