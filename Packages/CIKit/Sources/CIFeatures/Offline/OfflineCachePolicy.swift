import CIModels
import Foundation

// Logic thuần của bộ nhớ offline (Bài 15): khoá theo máy chủ, chọn job cần giữ, cắt log.
// File này KHÔNG import SwiftData, nên nằm được trong module CIFeatures và `swift test` chạy được
// trên Windows/Linux. Phần SwiftData nằm ở SwiftDataOfflineStore.swift (target app).

/// Tên "ngăn" chứa dữ liệu của một máy chủ trong bộ nhớ offline.
///
/// Mọi bản ghi đều mang khoá này. Đọc thì chỉ lấy bản ghi đúng khoá, nên job của máy chủ A
/// không bao giờ hiện ra khi đang xem máy chủ B, kể cả khi việc xoá dữ liệu cũ bị gián đoạn.
public enum OfflineServerKey {
    /// Máy chủ giả lập (demo).
    public static let demo = "demo"

    /// Máy chủ thật, theo địa chỉ: `https://ci.local:8443/` và `HTTPS://CI.local:8443` là một máy chủ.
    ///
    /// Có tiền tố "server:" nên không bao giờ trùng với khoá `demo`.
    public static func server(_ url: URL) -> String {
        var text = url.absoluteString
        while text.hasSuffix("/") {
            text.removeLast()
        }
        return "server:" + text.lowercased()
    }
}

/// Giới hạn dung lượng: bộ nhớ offline là bản sao để xem tạm, không phải kho lưu trữ lâu dài.
public enum OfflineCachePolicy {
    /// Giữ tối đa bấy nhiêu job (trang đầu là 30, cuộn thêm vài trang thì lên tới 100).
    public static let maxJobs = 100
    /// Giữ log của bấy nhiêu job xem gần nhất.
    public static let maxLogs = 10
    /// Mỗi log giữ tối đa bấy nhiêu byte ở CUỐI log: lỗi build thường nằm ở cuối.
    public static let maxLogBytes = 64 * 1024
    /// Danh sách tự làm mới mỗi 5 giây; chỉ ghi lại xuống máy tối đa mỗi 30 giây một lần.
    static let minimumJobSaveInterval: TimeInterval = 30

    /// Các job sẽ được lưu: theo đúng thứ tự đang hiển thị, bỏ job trùng, tối đa `limit` job.
    public static func jobsToKeep(_ jobs: [Job], limit: Int = maxJobs) -> [Job] {
        var seen = Set<String>()
        var kept: [Job] = []
        for job in jobs {
            guard kept.count < limit else { break }
            // `insert` trả về `inserted == false` nếu mã job đã có trong tập: job trùng
            if seen.insert(job.id).inserted {
                kept.append(job)
            }
        }
        return kept
    }

    /// Phần cuối của log, tối đa `maxBytes` byte UTF-8.
    ///
    /// Cắt ở đầu một dòng (sau ký tự "\n") để không có dòng bị cụt nửa chừng, và không bao giờ
    /// cắt giữa một ký tự nhiều byte (tiếng Việt, emoji). Một dòng duy nhất dài hơn giới hạn
    /// thì đành cắt giữa dòng, ở ranh giới ký tự.
    ///
    /// - Returns: đoạn được giữ, và `true` nếu đã bỏ bớt phần đầu.
    public static func logTail(_ text: String, maxBytes: Int = maxLogBytes) -> (text: String, isTruncated: Bool) {
        guard text.utf8.count > maxBytes else { return (text, false) }
        guard maxBytes > 0 else { return ("", true) }

        // Lùi từ cuối lại `maxBytes` byte, rồi tiến tới ranh giới ký tự gần nhất.
        let utf8 = text.utf8
        var start = utf8.index(utf8.endIndex, offsetBy: -maxBytes)
        while start < utf8.endIndex, String.Index(start, within: text) == nil {
            start = utf8.index(after: start)
        }
        let tail = text[start...]
        // Bỏ dòng cụt ở đầu, nếu sau nó còn dòng khác.
        if let newline = tail.firstIndex(of: "\n"), tail.index(after: newline) < tail.endIndex {
            return (String(tail[tail.index(after: newline)...]), true)
        }
        return (String(tail), true)
    }

    /// Những log cần xoá để chỉ còn `keep` log xem gần nhất.
    ///
    /// - Parameter viewedAt: mã job → lúc lưu log (mỗi lần mở log là một lần lưu lại).
    /// - Returns: mã các job cần xoá log, cũ nhất trước. Hai log cùng thời điểm thì xếp theo mã job,
    ///   để kết quả luôn giống nhau.
    public static func logsToRemove(viewedAt: [String: Date], keep: Int = maxLogs) -> [String] {
        let newestFirst = viewedAt.sorted { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
        }
        return newestFirst.dropFirst(max(keep, 0)).map(\.key).reversed()
    }

    /// Đã đủ lâu kể từ lần ghi trước chưa (xem `minimumJobSaveInterval`).
    static func shouldSaveJobs(lastSavedAt: Date?, now: Date) -> Bool {
        guard let lastSavedAt else { return true }
        return now.timeIntervalSince(lastSavedAt) >= minimumJobSaveInterval
    }
}

/// Danh sách job đọc từ bộ nhớ offline, kèm lúc lưu (để hiện "Đang xem dữ liệu lưu lúc …").
public struct CachedJobs: Equatable, Sendable {
    public var jobs: [Job]
    public var savedAt: Date

    public init(jobs: [Job], savedAt: Date) {
        self.jobs = jobs
        self.savedAt = savedAt
    }
}

/// Log đọc từ bộ nhớ offline.
public struct CachedLog: Equatable, Sendable {
    public var text: String
    public var savedAt: Date
    /// Log dài, chỉ giữ phần cuối (xem `OfflineCachePolicy.logTail`).
    public var isTruncated: Bool

    public init(text: String, savedAt: Date, isTruncated: Bool) {
        self.text = text
        self.savedAt = savedAt
        self.isTruncated = isTruncated
    }
}

/// Bộ nhớ offline đang dùng bao nhiêu (dòng thông tin trong Cài đặt).
public struct OfflineUsage: Equatable, Sendable {
    public var jobCount = 0
    public var logCount = 0
    /// Tổng số byte của dữ liệu đã lưu (không tính phần quản lý của SQLite).
    public var bytes = 0

    public init(jobCount: Int = 0, logCount: Int = 0, bytes: Int = 0) {
        self.jobCount = jobCount
        self.logCount = logCount
        self.bytes = bytes
    }
}

/// Đổi `Job` sang dữ liệu để lưu và ngược lại.
///
/// Lưu cả `Job` dưới dạng JSON thay vì tách từng trường thành cột: `Job` có tới 17 trường,
/// trong đó có `[String: JSONValue]`, và máy chủ thêm trường mới thì không phải sửa model lưu trữ.
/// Bù lại không lọc được theo trạng thái ngay trong cơ sở dữ liệu; app không cần việc đó.
public enum OfflineCodec {
    public static func data(for job: Job) -> Data? {
        try? JSONEncoder().encode(job)
    }

    public static func job(from data: Data) -> Job? {
        try? JSONDecoder().decode(Job.self, from: data)
    }
}
