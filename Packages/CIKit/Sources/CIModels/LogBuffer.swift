import Foundation

/// Ghép các đoạn log (byte) nhận được dần dần thành danh sách dòng để hiển thị.
///
/// `struct` thuần, không biết gì về mạng hay SwiftUI, nên test được rất dễ.
public struct LogBuffer: Equatable, Sendable {
    /// Các dòng đã hoàn chỉnh (đã gặp ký tự xuống dòng).
    public private(set) var lines: [String] = []
    /// Dòng cuối chưa có "\n": máy chủ còn đang in tiếp.
    private(set) var partialLine = ""
    /// Byte cuối chưa đủ để thành một ký tự UTF-8 (xem `LogText.splitCompleteUTF8`).
    private var pendingBytes = Data()

    /// Giới hạn số dòng giữ trong bộ nhớ: log build có thể dài hàng trăm nghìn dòng.
    package let maxLines: Int

    /// Giới hạn mặc định của màn Log.
    public static let defaultMaxLines = 20_000

    public init(maxLines: Int = LogBuffer.defaultMaxLines) {
        self.maxLines = maxLines
    }

    /// Mọi dòng để hiển thị, kể cả dòng đang in dở.
    public var displayLines: [String] {
        partialLine.isEmpty ? lines : lines + [partialLine]
    }

    /// Toàn bộ log dạng văn bản (để chia sẻ / sao chép).
    public var text: String {
        displayLines.joined(separator: "\n")
    }

    public mutating func append(_ data: Data) {
        guard !data.isEmpty else { return }
        let (complete, remainder) = LogText.splitCompleteUTF8(pendingBytes + data)
        pendingBytes = remainder

        // `decoding:` không bao giờ lỗi: byte hỏng được thay bằng "�" thay vì làm mất cả đoạn.
        let chunk = LogText.stripANSI(String(decoding: complete, as: UTF8.self))
            .replacingOccurrences(of: "\r\n", with: "\n")

        var pieces = (partialLine + chunk).components(separatedBy: "\n")
        partialLine = Self.lastSegmentAfterCarriageReturn(pieces.removeLast())
        lines.append(contentsOf: pieces.map(Self.lastSegmentAfterCarriageReturn))

        if lines.count > maxLines {
            lines.removeFirst(lines.count - maxLines)
        }
    }

    /// Thanh tiến độ trong terminal in "\r" để ghi đè lên chính dòng đó:
    /// "10%\r50%\r100%" hiển thị trên terminal là "100%". Ta làm giống vậy.
    private static func lastSegmentAfterCarriageReturn(_ line: String) -> String {
        guard line.contains("\r") else { return line }
        return line.split(separator: "\r", omittingEmptySubsequences: true).last.map(String.init) ?? ""
    }
}
