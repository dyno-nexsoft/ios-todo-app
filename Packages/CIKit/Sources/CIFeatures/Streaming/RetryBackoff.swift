import CIShared

// Bài 32: chờ giãn dần trước khi nối lại luồng SSE. Xem docs/bai-32-server-sent-events.md.

/// Thời gian chờ trước mỗi lần thử lại, gấp đôi sau mỗi lần hỏng liền nhau: 1 s, 2 s, 4 s… tối đa 30 s.
///
/// Vì sao không thử lại ngay? Máy chủ vừa khởi động lại, hay Wi-Fi chập chờn: thử ngay thì hỏng ngay,
/// lặp lại liên tục tốn pin và dồn yêu cầu lên máy chủ đúng lúc nó yếu nhất. Giãn dần ("exponential
/// backoff") cho máy chủ thời gian hồi lại. Nối được thì `reset()`, lần rớt sau lại bắt đầu từ 1 s.
///
/// App thật nhiều người dùng thường thêm "jitter" (cộng một khoảng ngẫu nhiên) để hàng nghìn máy không
/// cùng nối lại một lúc. Ở đây bỏ qua để test cho kết quả cố định (một bài tập trong tài liệu).
public struct RetryBackoff: Sendable, Equatable {
    public let first: Duration
    public let maximum: Duration
    private var upcoming: Duration

    public init(first: Duration = AppConfig.Streaming.firstRetryDelay,
                maximum: Duration = AppConfig.Streaming.maxRetryDelay) {
        self.first = first
        self.maximum = maximum
        upcoming = min(first, maximum)
    }

    /// Lần chờ kế tiếp; lần sau đó gấp đôi (không quá `maximum`).
    public mutating func nextDelay() -> Duration {
        let delay = upcoming
        upcoming = min(upcoming * 2, maximum)
        return delay
    }

    /// Đã nối lại được: lần hỏng sau lại chờ từ `first`.
    public mutating func reset() {
        upcoming = min(first, maximum)
    }
}
