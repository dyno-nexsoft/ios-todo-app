import CIModels
import CINetworking
import CIShared

// Bài 32: nghe luồng trạng thái máy chủ (`GET /status/events`), dùng chung cho danh sách job và tab Máy chủ.

/// Nghe `api.statusEvents()` và tự nối lại khi rớt, cho tới khi Task bị huỷ.
///
/// Trả về (kết thúc) khi:
/// - Task bị huỷ: rời màn hình, SwiftUI huỷ `.task`; vòng `for try await` dừng và kết nối đóng lại.
/// - Luồng không dùng được: máy chủ cũ (404), nền tảng không hỗ trợ, hoặc nối hỏng liền
///   `AppConfig.Streaming.maxFailedAttempts` lần. Khi đó màn hình chỉ còn tự làm mới định kỳ như trước Bài 32.
///
/// `@MainActor` như hai ViewModel dùng nó: các closure chạy ngay trên main actor, sửa được thuộc tính của
/// ViewModel mà không cần `Sendable`.
@MainActor
struct StatusEventFollower {
    let api: any CIAPI
    let clock: any Clock<Duration>
    var backoff = RetryBackoff()

    /// - Parameters:
    ///   - setLive: báo luồng đang chạy (`true`, ngay khi máy chủ nhận kết nối) hay đã rớt (`false`).
    ///   - handle: một sự kiện của máy chủ (không gồm `.connected`).
    ///   - reconnected: vừa nối lại được sau khi rớt. Luồng trạng thái KHÔNG phát lại những gì xảy ra
    ///     trong lúc rớt, nên đây là lúc tải lại danh sách.
    func run(
        setLive: (Bool) -> Void,
        handle: (StatusStreamEvent) async -> Void,
        reconnected: () async -> Void
    ) async {
        var backoff = backoff
        var failures = 0
        var connections = 0
        while !Task.isCancelled {
            var connected = false
            do {
                for try await event in api.statusEvents() {
                    guard event != .connected else {
                        connected = true
                        connections += 1
                        failures = 0
                        backoff.reset()
                        setLive(true)
                        if connections > 1 { await reconnected() }
                        continue
                    }
                    await handle(event)
                }
                // Máy chủ đóng luồng (khởi động lại, proxy cắt kết nối lâu): nối lại
            } catch let error as CIError where error.meansStreamUnavailable {
                setLive(false)
                return
            } catch {
                // Rớt mạng: nối lại sau một lúc
            }
            setLive(false)
            if !connected { failures += 1 }
            guard !Task.isCancelled, failures < AppConfig.Streaming.maxFailedAttempts else { return }
            do {
                try await clock.sleep(for: backoff.nextDelay())
            } catch {
                return   // bị huỷ trong lúc chờ
            }
        }
    }
}
