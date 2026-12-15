import Foundation

// Bài 26: chạy nhiều việc song song bằng TaskGroup. Xem docs/bai-26-swift-concurrency.md.

/// Chạy nhiều yêu cầu cùng lúc, có giới hạn, và gom kết quả TỪNG việc.
public enum Concurrently {
    /// Chạy `operation` cho mọi khoá, tối đa `maxConcurrent` việc cùng lúc.
    ///
    /// Mỗi việc lỗi riêng: lỗi được gói vào `Result.failure` của khoá đó, các việc khác vẫn chạy tiếp
    /// và vẫn có kết quả. (Nếu để lỗi ném ra khỏi task con, `withThrowingTaskGroup` sẽ huỷ cả nhóm.)
    ///
    /// Vì sao giới hạn? Máy chủ CI trong mạng nội bộ thường nhỏ; gửi 50 yêu cầu một lúc làm nó nghẽn,
    /// và URLSession cũng chỉ mở vài kết nối tới một máy chủ, phần còn lại xếp hàng và dễ hết giờ chờ.
    /// Cách làm: mở trước `maxConcurrent` task con, mỗi khi một task xong thì mới mở task kế tiếp
    /// ("cửa sổ trượt"). Số task đang chạy không bao giờ vượt giới hạn.
    ///
    /// - Parameters:
    ///   - keys: các khoá khác nhau (ví dụ mã job). Khoá trùng thì chỉ giữ một kết quả.
    ///   - maxConcurrent: số việc chạy cùng lúc tối đa, ít nhất 1.
    /// - Returns: kết quả của từng khoá.
    /// - Throws: chỉ `CancellationError`, khi Task đang chờ bị huỷ: không mở thêm việc mới, các việc
    ///   đang chạy bị huỷ theo (huỷ lan xuống task con là đặc điểm của structured concurrency).
    public static func results<Key: Hashable & Sendable, Value: Sendable>(
        for keys: [Key],
        maxConcurrent: Int,
        operation: @escaping @Sendable (Key) async throws -> Value
    ) async throws -> [Key: Result<Value, any Error>] {
        precondition(maxConcurrent > 0, "maxConcurrent phải lớn hơn 0")
        return try await withThrowingTaskGroup(of: (Key, Result<Value, any Error>).self) { group in
            var pending = keys[...]
            // Task con không bao giờ ném lỗi: lỗi của việc nào gói vào kết quả của việc đó.
            func add(_ key: Key) {
                group.addTask {
                    do {
                        return try await (key, .success(operation(key)))
                    } catch {
                        return (key, .failure(error))
                    }
                }
            }

            for _ in 0..<min(maxConcurrent, keys.count) {
                if let key = pending.popFirst() { add(key) }
            }
            var results: [Key: Result<Value, any Error>] = [:]
            // `group.next()`: chờ task con NÀO xong trước thì nhận kết quả của nó trước
            while let (key, result) = try await group.next() {
                results[key] = result
                if let next = pending.popFirst() {
                    // Đã bị huỷ thì dừng mở việc mới. Lỗi ném ra từ đây làm nhóm huỷ các task con
                    // còn lại và chờ chúng kết thúc rồi mới trả lỗi (không task con nào bị bỏ rơi).
                    try Task.checkCancellation()
                    add(next)
                }
            }
            return results
        }
    }

    /// Chạy một việc và gói kết quả hay lỗi vào `Result` (như `Result(catching:)`, nhưng cho hàm `async`).
    public static func capture<Value>(_ operation: () async throws -> Value) async -> Result<Value, any Error> {
        do {
            return try await .success(operation())
        } catch {
            return .failure(error)
        }
    }
}
