import CIModels
import Foundation

// Bài 23: "lần cuối đã thấy" danh sách job, lưu xuống máy để so sánh giữa các lần chạy.
// Logic thuần (chỉ Foundation): unit test chạy được cả bằng `swift test` trên Windows.

/// Những job CHƯA xong ở lần cuối app hỏi máy chủ, và lúc hỏi.
///
/// Vòng theo dõi lúc app mở (`JobWatcher`) và lần chạy nền (`BackgroundRefresher`) cùng đọc ghi
/// một bản này. Nhờ vậy job xong khi app đang đóng vẫn được báo, và mỗi job chỉ được báo một lần
/// dù bên nào thấy trước.
///
/// Chỉ giữ id của job chưa xong, không giữ cả job: `JobWatch.newlyFinished` chỉ cần biết
/// "lần trước job này còn đang chạy hay chờ không".
public struct SeenJobs: Codable, Equatable, Sendable {
    /// Id các job đang chạy hoặc đang chờ, sắp xếp để so sánh và ghi ra ổn định.
    var unfinishedIDs: [String]
    var seenAt: Date

    public init(unfinishedIDs: [String], seenAt: Date) {
        self.unfinishedIDs = unfinishedIDs.sorted()
        self.seenAt = seenAt
    }

    /// Ghi nhận một trang job vừa tải.
    public init(jobs: [Job], seenAt: Date) {
        self.init(unfinishedIDs: jobs.filter { !$0.state.isFinished }.map(\.id), seenAt: seenAt)
    }

    /// Lần thấy này quá cũ thì không dùng để báo nữa (xem `maximumAge`).
    func isFresh(now: Date) -> Bool {
        now.timeIntervalSince(seenAt) <= Self.maximumAge
    }

    /// 24 giờ. iOS có thể không đánh thức app suốt nhiều giờ (máy ở chế độ tiết kiệm pin, ít dùng
    /// app…). Mở lại sau hai ngày mà nhận một loạt thông báo về job xong từ hôm kia thì chỉ gây nhiễu.
    static let maximumAge: TimeInterval = 24 * 60 * 60
}

extension JobWatch {
    /// Job vừa xong so với lần thấy `seen`.
    ///
    /// `seen` là `nil` (chưa thấy lần nào, vừa đổi máy chủ, vừa bật thông báo) hoặc quá cũ thì
    /// không báo gì: chỉ ghi nhận cho lần sau.
    static func newlyFinished(since seen: SeenJobs?, current: [Job], now: Date) -> [Job] {
        guard let seen, seen.isFresh(now: now) else { return [] }
        return newlyFinished(unfinishedIDs: Set(seen.unfinishedIDs), current: current)
    }
}

/// Đọc và ghi `SeenJobs` trong UserDefaults.
///
/// Không cần App Group: chỉ app đọc ghi (widget không dùng). Unit test truyền UserDefaults riêng vào.
public struct SeenJobsStore {
    /// Khoá trong UserDefaults. Đổi cấu trúc `SeenJobs` thì đổi số phiên bản ở đây.
    public static let key = "background.seenJobs.v1"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Kho của app (`UserDefaults.standard`). UI test xoá khoá này lúc mở app (`ServerStore.forLaunch`).
    public static var standard: SeenJobsStore {
        SeenJobsStore(defaults: .standard)
    }

    public func load() -> SeenJobs? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(SeenJobs.self, from: data)
    }

    public func save(_ seen: SeenJobs) {
        guard let data = try? JSONEncoder().encode(seen) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// Quên lần thấy cũ: đổi máy chủ (id job của máy cũ không còn ý nghĩa), hoặc vừa bật thông báo
    /// (không báo dồn những job đã xong trong lúc công tắc còn tắt).
    public func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
