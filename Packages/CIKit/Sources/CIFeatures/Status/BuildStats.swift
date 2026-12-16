import CIModels
import Foundation

// Logic thuần của mục "Thống kê" (Bài 16): chỉ Foundation, không SwiftUI hay Charts.
// Nằm trong module CIFeatures để `swift test` chạy được trên Windows/Linux. Phần vẽ biểu đồ
// nằm ở BuildStatsSection.swift (target app, chỉ có trên nền tảng Apple).

/// Kết quả của một job ĐÃ XONG. Job đang chạy, đang chờ hay trạng thái lạ không có kết quả.
public enum BuildOutcome: CaseIterable, Hashable, Sendable {
    case succeeded
    case failed
    case cancelled

    /// `nil` nếu job chưa xong: thống kê bỏ qua những job này.
    public init?(_ state: JobState) {
        switch state {
        case .succeeded: self = .succeeded
        case .failed: self = .failed
        case .cancelled: self = .cancelled
        case .running, .queued, .unknown: return nil
        }
    }

    /// Trạng thái tương ứng, để dùng lại tên và màu của trạng thái job.
    public var state: JobState {
        switch self {
        case .succeeded: .succeeded
        case .failed: .failed
        case .cancelled: .cancelled
        }
    }
}

/// Số liệu cho biểu đồ, tính từ danh sách job máy chủ trả về (`CIAPI.jobs`).
///
/// Là `struct` thuần, tính một lần khi tải xong danh sách: view chỉ việc vẽ, còn unit test
/// kiểm tra được từng con số mà không cần Simulator.
public struct BuildStats: Equatable, Sendable {
    /// Một cột của biểu đồ thời gian chạy: một job đã xong.
    public struct Run: Identifiable, Equatable, Sendable {
        public let id: String
        public let runNumber: Int?
        public let outcome: BuildOutcome
        public let finishedAt: Date
        /// Số giây từ lúc bắt đầu tới lúc xong.
        public let duration: TimeInterval

        public init(id: String, runNumber: Int?, outcome: BuildOutcome, finishedAt: Date, duration: TimeInterval) {
            self.id = id
            self.runNumber = runNumber
            self.outcome = outcome
            self.finishedAt = finishedAt
            self.duration = duration
        }

        /// Nhãn trục ngang: "#107". Job không có số lần chạy thì dùng id.
        public var label: String { runNumber.map { "#\($0)" } ?? id }
    }

    /// Một cột của biểu đồ theo ngày: số job xong trong ngày, chia theo kết quả.
    public struct Day: Identifiable, Equatable, Sendable {
        /// Đầu ngày (00:00 theo lịch của máy).
        public let date: Date
        public var succeeded = 0
        public var failed = 0
        public var cancelled = 0

        public init(date: Date, succeeded: Int = 0, failed: Int = 0, cancelled: Int = 0) {
            self.date = date
            self.succeeded = succeeded
            self.failed = failed
            self.cancelled = cancelled
        }

        public var id: Date { date }
        var total: Int { succeeded + failed + cancelled }

        public func count(_ outcome: BuildOutcome) -> Int {
            switch outcome {
            case .succeeded: succeeded
            case .failed: failed
            case .cancelled: cancelled
            }
        }

        public mutating func add(_ outcome: BuildOutcome) {
            switch outcome {
            case .succeeded: succeeded += 1
            case .failed: failed += 1
            case .cancelled: cancelled += 1
            }
        }
    }

    /// Bao nhiêu job gần nhất lên biểu đồ thời gian chạy. Nhiều hơn thì cột quá mảnh, nhãn chồng nhau.
    public static let recentRunLimit = 10
    /// Biểu đồ theo ngày: hôm nay và 6 ngày trước.
    public static let dayCount = 7

    /// Các job xong gần nhất, xếp CŨ → MỚI (trái sang phải trên biểu đồ).
    public let runs: [Run]
    /// Đủ `dayCount` ngày, cũ → mới, kể cả ngày không có job nào (cột trống vẫn có chỗ trên trục).
    public let days: [Day]
    /// Thời gian chạy trung bình của các cột trong `runs`, KHÔNG tính job bị huỷ (huỷ giữa chừng
    /// nên thời gian không phản ánh một lần build thật). `nil` nếu không có job nào để tính.
    public let averageDuration: TimeInterval?

    /// - Parameters:
    ///   - jobs: danh sách job theo bất kỳ thứ tự nào (máy chủ trả mới → cũ).
    ///   - now: thời điểm tính, để xác định "hôm nay". Test truyền ngày cố định.
    ///   - calendar: lịch dùng để chia ngày (múi giờ của máy). Test truyền lịch UTC cố định.
    public init(
        jobs: [Job],
        now: Date,
        calendar: Calendar = .current,
        recentRunLimit: Int = BuildStats.recentRunLimit,
        dayCount: Int = BuildStats.dayCount
    ) {
        // Bước 1: chỉ giữ job đã xong (bỏ đang chạy, đang chờ, trạng thái lạ).
        let finished = jobs.compactMap { job in BuildOutcome(job.state).map { (job, $0) } }

        // Bước 2: cột thời gian chạy. Cần đủ giờ bắt đầu và giờ xong; job bị huỷ khi còn trong
        // hàng đợi thì không có giờ bắt đầu nên tự bị loại.
        let allRuns = finished.compactMap { job, outcome -> Run? in
            guard let startedAt = job.startedAt, let finishedAt = job.finishedAt,
                  finishedAt >= startedAt
            else { return nil }
            return Run(id: job.id, runNumber: job.runNumber, outcome: outcome,
                       finishedAt: finishedAt, duration: finishedAt.timeIntervalSince(startedAt))
        }
        runs = Array(allRuns.sorted { $0.finishedAt > $1.finishedAt }.prefix(max(0, recentRunLimit)).reversed())

        let counted = runs.filter { $0.outcome != .cancelled }
        averageDuration = counted.isEmpty
            ? nil
            : counted.map(\.duration).reduce(0, +) / Double(counted.count)

        // Bước 3: nhóm theo ngày. Dùng `startOfDay` của lịch chứ không chia 86 400 giây,
        // vì ngày có giờ mùa hè chỉ dài 23 hoặc 25 giờ.
        let today = calendar.startOfDay(for: now)
        var days: [Day] = []
        for offset in stride(from: max(1, dayCount) - 1, through: 0, by: -1) {
            if let date = calendar.date(byAdding: .day, value: -offset, to: today) {
                days.append(Day(date: calendar.startOfDay(for: date)))
            }
        }
        for (job, outcome) in finished {
            // Job xong mà máy chủ không gửi giờ xong thì lấy giờ gần nhất có được.
            guard let date = job.finishedAt ?? job.startedAt ?? job.createdAt else { continue }
            // Tính `startOfDay` MỘT lần cho mỗi job, ngoài closure của `firstIndex` (Bài 29): trước đây
            // nó nằm trong closure nên bị tính lại cho từng ngày được so, mà trên Windows mỗi lần tốn
            // vài chục micro giây. Xem docs/bai-29-toi-uu-theo-so-do.md
            let day = calendar.startOfDay(for: date)
            guard let index = days.firstIndex(where: { $0.date == day })
            else { continue }   // ngoài khoảng `dayCount` ngày
            days[index].add(outcome)
        }
        self.days = days
    }

    /// Tổng số job xong trong `days`, theo kết quả.
    func total(_ outcome: BuildOutcome) -> Int {
        days.map { $0.count(outcome) }.reduce(0, +)
    }

    /// Tỉ lệ thành công (0…1) trong `days`: thành công / (thành công + lỗi). Job bị huỷ không tính
    /// là lỗi, vì thường là người dùng tự huỷ. `nil` khi chưa có job nào thành công hay lỗi.
    public var successRate: Double? {
        let succeeded = total(.succeeded)
        let decided = succeeded + total(.failed)
        return decided == 0 ? nil : Double(succeeded) / Double(decided)
    }

    /// Không có gì để vẽ: chưa có job nào xong.
    public var isEmpty: Bool { runs.isEmpty && days.allSatisfy { $0.total == 0 } }

    /// Đơn vị trục dọc của biểu đồ thời gian chạy.
    public enum DurationUnit: Equatable, Sendable {
        case seconds, minutes

        /// Số giây trong một đơn vị: chia `duration` cho số này để ra giá trị trên trục.
        public var divisor: TimeInterval { self == .seconds ? 1 : 60 }
    }

    /// Job dài nhất dưới 2 phút thì vẽ theo giây: máy chủ thật có job chỉ chạy 20 giây, vẽ theo phút
    /// thì trục chỉ có "0,2 / 0,4 / 0,6", khó đọc. Dài hơn thì theo phút như trước.
    public var durationUnit: DurationUnit {
        (runs.map(\.duration).max() ?? 0) < 120 ? .seconds : .minutes
    }
}
