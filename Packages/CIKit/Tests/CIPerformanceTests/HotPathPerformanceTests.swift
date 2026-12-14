import Foundation
import XCTest
@testable import CIFeatures
@testable import CIModels

// Performance test (Bài 22): đo thời gian các "đường nóng", những đoạn code chạy trên dữ liệu lớn
// mà người dùng phải chờ. Giải thích chung: docs/snapshot-va-hieu-nang.md
//
// Dùng XCTest (không phải Swift Testing) vì chỉ XCTest có `measure`. Mỗi test làm ba việc:
// 1. Đo MỘT lần bằng `ContinuousClock` và so với ngưỡng thô (vài giây). Ngưỡng rất rộng: chỉ để bắt
//    lỗi kiểu "lỡ tay viết vòng lặp lồng nhau O(n²)", không phải để bắt chậm đi 10%.
// 2. Đo thêm vài lần, in trung vị / nhanh nhất / chậm nhất ra log (và file báo cáo nếu CI yêu cầu).
// 3. Trên Apple: `measure(metrics:)` của XCTest, Xcode hiện kết quả trong báo cáo test và cho đặt
//    baseline trên máy của mình. KHÔNG đặt baseline trên CI: xem lý do trong tài liệu.
final class HotPathPerformanceTests: XCTestCase {
    /// Lọc + tìm kiếm trong 10 000 job: chạy mỗi lần người dùng gõ một chữ vào ô tìm kiếm (Bài 17).
    func testFilteringTenThousandJobs() {
        let jobs = PerformanceFixtures.jobs(count: 10_000)
        // Đáp án tính bằng cách khác (đọc thẳng các trường), để chắc phép đo đo đúng việc cần đo
        let expected = jobs.filter { job in
            job.state == .failed && job.title.contains("test")
                && job.actionParams?["branch"]?.stringValue?.contains("sync") == true
        }.count
        XCTAssertGreaterThan(expected, 0)

        var found = 0
        measureHotPath("Lọc và tìm \"test sync\" trong 10 000 job", limit: .seconds(10)) {
            found = JobSearch.filter(jobs, query: "Test SYNC", state: .failed).count
        }
        XCTAssertEqual(found, expected)
    }

    /// Thống kê của tab Máy chủ (Bài 16) trên 5 000 job.
    func testBuildStatsForFiveThousandJobs() throws {
        let jobs = PerformanceFixtures.jobs(count: 5_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))

        var stats: BuildStats?
        measureHotPath("Thống kê (BuildStats) trên 5 000 job", limit: .seconds(10)) {
            stats = BuildStats(jobs: jobs, now: PerformanceFixtures.now, calendar: calendar)
        }
        let result = try XCTUnwrap(stats)
        XCTAssertEqual(result.runs.count, BuildStats.recentRunLimit)
        XCTAssertEqual(result.days.count, BuildStats.dayCount)
    }

    /// Đọc JSON một trang 5 000 job (khoảng 2,7 MB), bằng đúng JSONDecoder app dùng (CIDate.makeDecoder).
    func testDecodingLargeJobPage() throws {
        let json = PerformanceFixtures.jobPageJSON(count: 5_000)
        var page: JobPage?
        var failure: Error?
        measureHotPath("Đọc JSON trang 5 000 job (\(json.count / 1_024) KB)", limit: .seconds(20)) {
            do {
                page = try CIDate.makeDecoder().decode(JobPage.self, from: json)
            } catch {
                failure = error
            }
        }
        XCTAssertNil(failure)
        let jobs = try XCTUnwrap(page).jobs
        XCTAssertEqual(jobs.count, 5_000)
        let first = try XCTUnwrap(jobs.first)
        XCTAssertEqual(first.id, "j-perf-5000")
        XCTAssertEqual(first.state, .succeeded)
        // Giờ trong JSON có phần lẻ .668286 giây; CIDate giữ tới mili giây
        let createdAt = try XCTUnwrap(first.createdAt).timeIntervalSince1970
        XCTAssertEqual(createdAt, PerformanceFixtures.now.timeIntervalSince1970 + 0.668, accuracy: 0.000_1)
    }

    /// Cắt phần cuối của log 50 000 dòng để đưa cho mô hình AI (Bài 24).
    func testTrimmingLongLogForAI() {
        let log = PerformanceFixtures.longLog(lineCount: 50_000)
        var excerpt: LogExcerpt?
        measureHotPath("Cắt log 50 000 dòng (\(log.utf8.count / 1_024) KB) cho AI", limit: .seconds(10)) {
            excerpt = LogExcerpt.tail(of: log)
        }
        XCTAssertEqual(excerpt?.isTrimmed, true)
        XCTAssertEqual(excerpt?.text.hasSuffix("** TEST FAILED **"), true)
        XCTAssertLessThanOrEqual(excerpt?.text.count ?? .max, 3_000)
    }
}
