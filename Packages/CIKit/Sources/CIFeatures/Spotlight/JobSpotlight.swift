import CIModels
import CIShared
import Foundation

// Bài 23: tìm job bằng Spotlight (vuốt xuống ở màn hình chính rồi gõ "Chạy test", "#107"…).
// File này là logic thuần (chỉ Foundation): đổi Job thành nội dung tìm kiếm, chọn mục cần ghi lại.
// Phần gọi Core Spotlight nằm ở CoreSpotlightIndex.swift. Xem docs/bai-23-chay-nen-va-spotlight.md.

/// Nội dung tìm kiếm của một job, chưa phụ thuộc Core Spotlight (CoreSpotlightIndex đổi thành
/// `CSSearchableItem`).
///
/// CHỈ lấy từ dữ liệu của job (số, tên, trạng thái, nhánh): không bao giờ có địa chỉ máy chủ hay
/// API key. Chỉ mục Spotlight nằm trên máy, nhưng hiện ra ở màn hình chính cho bất kỳ ai cầm máy.
public struct JobSpotlightEntry: Equatable, Sendable {
    public let jobID: String
    /// "#107 · Chạy test"
    public let title: String
    /// "Lỗi · feature/sync"
    public let contentDescription: String
    /// Từ khoá phụ: gõ "107", "xcode.test", tên nhánh… cũng ra job này.
    public let keywords: [String]

    public init(jobID: String, title: String, contentDescription: String, keywords: [String]) {
        self.jobID = jobID
        self.title = title
        self.contentDescription = contentDescription
        self.keywords = keywords
    }

    /// Id của mục trong chỉ mục: chính deep link của job (`ciapp://job/j-demo-107`).
    public var uniqueIdentifier: String {
        JobSpotlight.uniqueIdentifier(forJobID: jobID)
    }
}

public enum JobSpotlight {
    /// Nhóm (domain) chứa mọi mục job: ngắt kết nối hay đổi máy chủ thì xoá cả nhóm một lần.
    public static let domainIdentifier = "jobs"

    /// Id của mục = deep link của job. Chạm vào kết quả Spotlight, iOS trả lại id này và app mở
    /// nó bằng đúng đường của deep link (`AppRouter.open`), không cần cách phân tích thứ hai.
    public static func uniqueIdentifier(forJobID id: String) -> String {
        DeepLink.job(id: id).url.absoluteString
    }

    /// Đọc lại id của mục khi người dùng chạm vào kết quả. Chỉ nhận link mở job: id lạ thì `nil`.
    public static func deepLink(forIdentifier identifier: String) -> DeepLink? {
        guard let url = URL(string: identifier), let link = DeepLink(url: url),
              case .job = link
        else { return nil }
        return link
    }

    /// Đổi một job thành nội dung tìm kiếm.
    /// - Parameters:
    ///   - displayName: tên dễ đọc theo ngôn ngữ của app ("Chạy test"), `nil` = dùng tên action.
    ///     Truyền vào vì tên này dịch bằng `LocalizedStringResource`, chỉ có trên Apple.
    ///   - stateTitle: tên trạng thái đã dịch ("Lỗi"), cùng lý do.
    public static func entry(for job: Job, displayName: String?, stateTitle: String) -> JobSpotlightEntry {
        let number = job.runNumber.map { "#\($0)" }
        let name = displayName ?? job.title
        var branch: String?
        if case .string(let text)? = job.actionParams?["branch"], !text.isEmpty {
            branch = text
        }

        var keywords: [String] = []
        let candidates = [job.id, job.actionName, displayName, number, job.runNumber.map(String.init), stateTitle, branch]
        for case let word? in candidates where !word.isEmpty && !keywords.contains(word) {
            keywords.append(word)
        }

        return JobSpotlightEntry(
            jobID: job.id,
            title: [number, name].compactMap(\.self).joined(separator: " · "),
            contentDescription: [stateTitle, branch].compactMap(\.self).joined(separator: " · "),
            keywords: keywords
        )
    }

    /// Các mục cần ghi (mới, hoặc đã đổi như "Đang chạy" → "Thành công") so với những gì đã ghi.
    /// Danh sách tự làm mới mỗi 5 giây: chỉ ghi phần đổi thì Spotlight không phải làm lại cả 30 mục.
    static func changedEntries(_ entries: [JobSpotlightEntry],
                               indexed: [String: JobSpotlightEntry]) -> [JobSpotlightEntry] {
        entries.filter { indexed[$0.jobID] != $0 }
    }
}

/// Nơi ghi nội dung tìm kiếm. App dùng `CoreSpotlightIndex`, unit test dùng bản ghi lại.
@MainActor
public protocol JobSpotlightIndexing {
    /// Thêm hoặc thay các mục (cùng `uniqueIdentifier` thì mục mới thay mục cũ).
    func index(_ entries: [JobSpotlightEntry])
    /// Xoá mọi mục job (ngắt kết nối, đổi máy chủ).
    func removeAll()
}

/// Giữ chỉ mục Spotlight khớp với danh sách job đã tải (JobsViewModel gọi `update` mỗi lần danh sách đổi).
///
/// Job cũ trôi khỏi trang đầu vẫn giữ trong chỉ mục: nó vẫn là job thật trên máy chủ. Chỉ mục chỉ
/// xoá khi đổi máy chủ hay ngắt kết nối (RootView gọi `removeAll()` của `CoreSpotlightIndex`).
@MainActor
public final class JobSpotlightIndexer {
    private let index: any JobSpotlightIndexing
    private let displayName: (Job) -> String?
    private let stateTitle: (JobState) -> String
    /// Những gì đã ghi, theo id job. Mỗi lần mở app (hay đổi máy chủ) bắt đầu lại từ trống.
    private var indexed: [String: JobSpotlightEntry] = [:]

    public init(index: any JobSpotlightIndexing,
                displayName: @escaping (Job) -> String?,
                stateTitle: @escaping (JobState) -> String) {
        self.index = index
        self.displayName = displayName
        self.stateTitle = stateTitle
    }

    public func update(with jobs: [Job]) {
        let entries = jobs.map { JobSpotlight.entry(for: $0, displayName: displayName($0), stateTitle: stateTitle($0.state)) }
        let changed = JobSpotlight.changedEntries(entries, indexed: indexed)
        guard !changed.isEmpty else { return }
        for entry in changed {
            indexed[entry.jobID] = entry
        }
        index.index(changed)
    }
}
