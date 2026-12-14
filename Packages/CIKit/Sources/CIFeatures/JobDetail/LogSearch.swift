import Foundation

/// Tìm chữ trong log (ô tìm kiếm của màn Log, Bài 26).
///
/// Log có thể dài 20.000 dòng, mỗi dòng phải chuẩn hoá (bỏ dấu, chữ thường) trước khi so: vài chục
/// mili giây trên iPhone, quá lâu để làm trên main thread sau mỗi phím gõ. Nên:
/// - `LogViewModel` chờ người dùng ngừng gõ một chút rồi mới tìm (debounce), gõ tiếp thì huỷ lần cũ;
/// - việc tìm chạy trên luồng nền (`@concurrent`) và tự kiểm tra định kỳ xem đã bị huỷ chưa.
public enum LogSearch {
    /// Cứ chừng này dòng thì kiểm tra huỷ một lần: đủ thưa để không tốn công, đủ dày để dừng nhanh.
    static let cancellationCheckInterval = 500

    /// Chữ trong ô tìm kiếm có cần tìm không (không tính khoảng trắng).
    public static func isActive(_ query: String) -> Bool {
        !JobSearch.terms(of: query).isEmpty
    }

    /// Số thứ tự các dòng chứa ĐỦ các từ của `query`, không phân biệt hoa thường và dấu tiếng Việt
    /// ("loi" khớp "Lỗi"), giữ thứ tự.
    ///
    /// `@concurrent`: luôn chạy trên luồng nền của Swift, kể cả khi được gọi từ main actor.
    /// Swift 6.2 trở đi, hàm `async` không gắn actor có thể chạy trên actor của nơi gọi (khi bật
    /// `NonisolatedNonsendingByDefault`); ghi rõ `@concurrent` để không phụ thuộc cấu hình đó.
    /// - Throws: `CancellationError` nếu Task bị huỷ giữa chừng (người dùng đã gõ chữ khác).
    @concurrent
    public static func matchingLines(in lines: [String], query: String) async throws -> [Int] {
        try matches(in: lines, query: query)
    }

    /// Bản đồng bộ của `matchingLines`, cũng dừng khi Task hiện tại bị huỷ.
    static func matches(in lines: [String], query: String) throws -> [Int] {
        let terms = JobSearch.terms(of: query)
        guard !terms.isEmpty else { return [] }
        var result: [Int] = []
        for (index, line) in lines.enumerated() {
            // Huỷ trong Swift là "hợp tác" (cooperative): `task.cancel()` chỉ bật một cờ. Code chạy lâu
            // phải tự hỏi cờ đó; `checkCancellation` ném CancellationError khi cờ đã bật.
            if index.isMultiple(of: cancellationCheckInterval) {
                try Task.checkCancellation()
            }
            let text = JobSearch.normalize(line)
            if terms.allSatisfy({ text.contains($0) }) {
                result.append(index)
            }
        }
        return result
    }
}
