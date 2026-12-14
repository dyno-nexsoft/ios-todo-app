import Foundation
import Testing

/// Đồng hồ giả cho test (Bài 26): thời gian chỉ trôi khi test gọi `advance(by:)`.
///
/// Code của app nhận `any Clock<Duration>` qua init. App truyền `ContinuousClock()` (đồng hồ thật),
/// test truyền đồng hồ này, nên test debounce 300 ms hay chu kỳ đọc log 2 giây chạy tức thì và luôn
/// cho cùng một kết quả, không phụ thuộc máy CI nhanh hay chậm.
///
/// Cách dùng:
/// 1. code cần chờ gọi `clock.sleep(for:)` → bị treo lại ("người ngủ");
/// 2. test chờ có đủ người ngủ (`waitForSleepers`) để chắc code đã tới chỗ chờ;
/// 3. test gọi `advance(by:)` → mọi người ngủ đã tới giờ được đánh thức.
///
/// `@unchecked Sendable`: trạng thái bên trong được bảo vệ bằng `NSLock`, trình biên dịch không tự
/// kiểm tra được điều đó. (Không dùng `Mutex` của module Synchronization vì nó cần iOS 18, macOS 15.)
final class ManualClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration

        func advanced(by duration: Duration) -> Instant {
            Instant(offset: offset + duration)
        }

        func duration(to other: Instant) -> Duration {
            other.offset - offset
        }

        static func < (lhs: Instant, rhs: Instant) -> Bool {
            lhs.offset < rhs.offset
        }
    }

    private struct Sleeper {
        let id: Int
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [Sleeper] = []
    private var nextID = 0
    /// Test đang chờ có ít nhất `count` người ngủ.
    private var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    var now: Instant { locked { current } }
    var minimumResolution: Duration { .zero }

    /// Số lời gọi `sleep` đang chờ.
    var pendingSleeperCount: Int { locked { sleepers.count } }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        let id = locked {
            nextID += 1
            return nextID
        }
        // `withTaskCancellationHandler`: lời gọi đang treo ở continuation không tự biết Task bị huỷ.
        // `onCancel` chạy NGAY khi `task.cancel()` được gọi (ở luồng của người gọi cancel): tìm
        // người ngủ này và đánh thức bằng CancellationError, giống `Task.sleep` thật.
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                enum Outcome { case wait, resume, cancel }
                var ready: [CheckedContinuation<Void, Never>] = []
                let outcome: Outcome = locked {
                    // Kiểm tra trong khoá: nếu bị huỷ TRƯỚC khi đăng ký thì `onCancel` đã chạy và không
                    // thấy ai để đánh thức, nên phải tự ném lỗi ở đây; nếu huỷ SAU khi đăng ký thì
                    // `onCancel` (cũng lấy khoá) sẽ thấy và đánh thức. Không trường hợp nào bị treo mãi.
                    if Task.isCancelled { return .cancel }
                    if deadline <= current { return .resume }
                    sleepers.append(Sleeper(id: id, deadline: deadline, continuation: continuation))
                    ready = takeReadyWaiters()
                    return .wait
                }
                switch outcome {
                case .cancel: continuation.resume(throwing: CancellationError())
                case .resume: continuation.resume()
                case .wait: ready.forEach { $0.resume() }
                }
            }
        } onCancel: {
            let sleeper: Sleeper? = locked {
                guard let index = sleepers.firstIndex(where: { $0.id == id }) else { return nil }
                return sleepers.remove(at: index)
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Cho thời gian trôi thêm `duration`, đánh thức mọi người ngủ đã tới giờ (theo thứ tự giờ hẹn).
    func advance(by duration: Duration) {
        let due: [Sleeper] = locked {
            current = current.advanced(by: duration)
            let due = sleepers.filter { $0.deadline <= current }.sorted { $0.deadline < $1.deadline }
            sleepers.removeAll { $0.deadline <= current }
            return due
        }
        for sleeper in due {
            sleeper.continuation.resume()
        }
    }

    /// Chờ tới khi có ít nhất `count` lời gọi `sleep` đang chờ (code đã chạy tới chỗ chờ đồng hồ).
    func waitForSleepers(count: Int = 1) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let isReady: Bool = locked {
                if sleepers.count >= count { return true }
                waiters.append((count, continuation))
                return false
            }
            if isReady { continuation.resume() }
        }
    }

    /// Gọi trong khoá: lấy ra các test đang chờ đã đủ số người ngủ.
    private func takeReadyWaiters() -> [CheckedContinuation<Void, Never>] {
        let ready = waiters.filter { $0.count <= sleepers.count }.map(\.continuation)
        waiters.removeAll { $0.count <= sleepers.count }
        return ready
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

/// Chờ tới khi `condition` đúng, chỉ nhường lượt cho các Task khác (`Task.yield`), không chờ thời gian
/// thật. Dùng khi kết quả đến qua một Task không có "tay cầm" để `await` (ví dụ `onTermination`).
///
/// `isolation: #isolation`: hàm chạy trên actor của nơi gọi (main actor trong test ViewModel), nên
/// `condition` đọc được thuộc tính `@MainActor` mà không phải gửi closure sang luồng khác.
func eventually(
    _ message: Comment = "Điều kiện không thành đúng",
    isolation: isolated (any Actor)? = #isolation,
    sourceLocation: SourceLocation = #_sourceLocation,
    _ condition: () async -> Bool
) async {
    for _ in 0..<100_000 {
        if await condition() { return }
        await Task.yield()
    }
    Issue.record(message, sourceLocation: sourceLocation)
}
