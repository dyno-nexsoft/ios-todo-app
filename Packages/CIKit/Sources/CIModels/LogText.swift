import Foundation

/// Xử lý văn bản log đọc theo từng đoạn byte.
package enum LogText {
    /// Tách `data` thành phần UTF-8 hoàn chỉnh và phần thừa ở cuối.
    ///
    /// Log được đọc theo BYTE (`offset`), nên một đoạn có thể bị cắt giữa một ký tự nhiều byte
    /// (chữ "ệ" = 3 byte, emoji "✅" = 3 byte, "🔍" = 4 byte). Giải mã ngay sẽ ra ký tự lỗi "�".
    /// Ta giữ lại phần thừa, ghép với đoạn sau rồi mới giải mã.
    static func splitCompleteUTF8(_ data: Data) -> (complete: Data, remainder: Data) {
        let bytes = [UInt8](data)
        guard !bytes.isEmpty else { return (data, Data()) }

        // Lùi tối đa 3 byte từ cuối để tìm byte bắt đầu của ký tự cuối cùng.
        var index = bytes.count - 1
        var continuation = 0
        while index >= 0, continuation < 3, bytes[index] & 0b1100_0000 == 0b1000_0000 {
            continuation += 1
            index -= 1
        }
        guard index >= 0 else { return (data, Data()) }

        let lead = bytes[index]
        let expectedLength: Int
        switch lead {
        case 0b0000_0000...0b0111_1111: expectedLength = 1
        case 0b1100_0000...0b1101_1111: expectedLength = 2
        case 0b1110_0000...0b1110_1111: expectedLength = 3
        case 0b1111_0000...0b1111_0111: expectedLength = 4
        default: expectedLength = 1   // byte lỗi: không giữ lại
        }
        let available = bytes.count - index
        if available < expectedLength {
            return (Data(bytes[..<index]), Data(bytes[index...]))
        }
        return (data, Data())
    }

    /// Bỏ mã màu ANSI (ví dụ `\u{1B}[32m`) mà script trên máy chủ in ra cho terminal.
    package static func stripANSI(_ text: String) -> String {
        text.replacing(/\u{1B}\[[0-9;?]*[A-Za-z]/, with: "")
    }
}
