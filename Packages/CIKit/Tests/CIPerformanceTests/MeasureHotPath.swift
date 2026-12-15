import Foundation
import XCTest

/// Số lần đo để lấy trung vị (kể cả lần đầu so với ngưỡng thô).
private let iterations = 5

extension XCTestCase {
    /// Đo `work`: so lần đầu với ngưỡng thô, in trung vị của vài lần đo, và trên Apple gọi thêm
    /// `measure(metrics:)` để Xcode hiện số liệu (thời gian, CPU, bộ nhớ) trong báo cáo test.
    ///
    /// Vì sao trên Windows/Linux không gọi `measure { }` của XCTest? Bản XCTest ở đó
    /// (swift-corelibs-xctest) chỉ có `measure(block:)`, không có `measure(metrics:)`, `XCTClockMetric`
    /// hay `XCTMeasureOptions` (đã thử biên dịch trên Windows), và nó TỰ ĐÁNH ĐỎ test khi 10 lần đo
    /// lệch nhau hơn 10% và hơn 0,1 giây (đã thử: test ngủ 0,06 / 0,6 giây xen kẽ thì đỏ). Máy CI dùng
    /// chung nên số đo dao động như vậy là chuyện thường: test sẽ đỏ ngẫu nhiên dù code không chậm đi.
    /// Vì vậy ở đó tự đo bằng `ContinuousClock` và chỉ in ra.
    func measureHotPath(
        _ name: String,
        limit: Duration,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ work: @escaping () -> Void
    ) {
        let clock = ContinuousClock()
        // 1. Lần đầu (gồm cả chi phí "khởi động" như cấp phát bộ nhớ lần đầu): so với ngưỡng thô
        let first = clock.measure(work)
        XCTAssertLessThan(first, limit,
                          "\(name): \(PerformanceReport.format(first)) vượt ngưỡng thô \(PerformanceReport.format(limit))",
                          file: file, line: line)

        // 2. Đo thêm, ghi trung vị: ít bị ảnh hưởng bởi một lần chạy chậm bất thường hơn trung bình
        var samples = [first]
        for _ in 1..<iterations {
            samples.append(clock.measure(work))
        }
        PerformanceReport.record(name, samples: samples, limit: limit)

        // 3. XCTest của Apple: Xcode hiện kết quả, cho đặt baseline (chỉ nên đặt trên máy của mình)
        #if canImport(Darwin)
        let options = XCTMeasureOptions()
        options.iterationCount = iterations
        measure(metrics: [XCTClockMetric(), XCTCPUMetric(), XCTMemoryMetric()], options: options, block: work)
        #endif
    }
}

/// In số đo ra log, và ghi thêm thành bảng Markdown nếu có biến môi trường `PERF_REPORT_FILE`
/// (CI có thể chép bảng đó vào tóm tắt của lần chạy, xem docs/bai-22-snapshot-va-hieu-nang.md).
enum PerformanceReport {
    static let fileVariable = "PERF_REPORT_FILE"
    static let header = "| Đường nóng | Trung vị | Nhanh nhất | Chậm nhất | Ngưỡng thô |\n|---|---:|---:|---:|---:|\n"

    static func record(_ name: String, samples: [Duration], limit: Duration) {
        let sorted = samples.sorted()
        let median = sorted[sorted.count / 2]
        let fastest = sorted[0]
        let slowest = sorted[sorted.count - 1]
        print("⏱ \(name): trung vị \(format(median)), nhanh nhất \(format(fastest)), chậm nhất \(format(slowest)) "
            + "(\(samples.count) lần, ngưỡng thô \(format(limit)))")
        append("| \(name) | \(format(median)) | \(format(fastest)) | \(format(slowest)) | \(format(limit)) |\n")
    }

    /// "12.3 ms" hoặc "1.234 s". Dấu chấm thập phân cố định, không theo ngôn ngữ của máy.
    static func format(_ duration: Duration) -> String {
        let milliseconds = Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000
        return milliseconds < 1_000
            ? String(format: "%.1f ms", milliseconds)
            : String(format: "%.3f s", milliseconds / 1_000)
    }

    private static func append(_ row: String) {
        guard let path = ProcessInfo.processInfo.environment[fileVariable], !path.isEmpty else { return }
        let url = URL(fileURLWithPath: path)
        var text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        if !text.contains(header) {
            text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + header
        }
        text += row
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            print("Không ghi được báo cáo hiệu năng vào \(path): \(error)")
        }
    }
}
