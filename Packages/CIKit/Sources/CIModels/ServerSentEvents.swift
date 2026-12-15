import Foundation

// Bài 32: Server-Sent Events (SSE). Xem docs/bai-32-server-sent-events.md.
//
// File này chỉ là phần "đọc chữ": nhận từng byte máy chủ gửi về, ghép thành dòng, ghép dòng thành
// frame. Không có mạng, không có `async`, nên unit test chạy được trên Windows/Linux.

/// Một frame SSE đã ghép xong (một "sự kiện" theo chuẩn WHATWG HTML, mục Server-sent events).
///
/// Trên dây, mỗi frame là vài dòng `tên: giá trị`, kết thúc bằng một dòng trống:
/// ```
/// id: 1/2048
/// event: log
/// data: {"chunk":"Resolving dependencies...\n","offset":2048}
///
/// ```
public struct SSEFrame: Sendable, Equatable {
    /// Tên sự kiện (`event:`). Frame không có dòng `event:` thì chuẩn quy định là `"message"`.
    public var event: String
    /// Nội dung (`data:`). Nhiều dòng `data:` được nối bằng `\n`.
    public var data: String
    /// Giá trị `id:` của RIÊNG frame này. `nil` = frame không có dòng `id:`.
    /// Mã để nối lại (`Last-Event-ID`) thì đọc ở `SSEParser.lastEventID`: theo chuẩn, nó giữ nguyên qua các frame không có `id:`.
    public var id: String?

    public init(event: String = "message", data: String, id: String? = nil) {
        self.event = event
        self.data = data
        self.id = id
    }
}

/// Ghép byte thành frame SSE, theo đúng chuẩn WHATWG:
/// - một dòng kết thúc bằng LF, CR, hoặc CRLF;
/// - dòng trống kết thúc frame; frame không có `data:` thì bỏ (chỉ có `id:` vẫn cập nhật `lastEventID`);
/// - dòng bắt đầu bằng `:` là chú thích (máy chủ gửi `: keepalive` mỗi 15 giây để giữ kết nối), bỏ qua;
/// - `tên: giá trị`: bỏ MỘT dấu cách ngay sau dấu `:` (`data:  a` giữ lại một dấu cách); dòng không có `:`
///   thì cả dòng là tên, giá trị rỗng;
/// - `id` chứa ký tự NUL thì bỏ; `retry` chỉ nhận chữ số; tên lạ thì bỏ;
/// - BOM UTF-8 ở đầu luồng thì bỏ; frame dở dang khi luồng đóng thì KHÔNG phát (chuẩn quy định vậy).
///
/// Vì sao tự tách dòng, không dùng `URLSession.AsyncBytes.lines`? `lines` bỏ qua dòng trống, mà dòng
/// trống chính là dấu hiệu kết thúc frame. Dùng `lines` thì không biết frame nào kết thúc ở đâu.
public struct SSEParser: Sendable {
    /// Mã sự kiện gần nhất máy chủ gửi (`id:`). Rớt mạng thì gửi lại trong header `Last-Event-ID`.
    public private(set) var lastEventID = ""
    /// Máy chủ đề nghị chờ chừng này mili giây trước khi nối lại (`retry:`). `nil` = máy chủ không nói.
    public private(set) var retryMilliseconds: Int?

    private var lineBytes: [UInt8] = []
    /// Byte trước là CR: nếu byte này là LF thì đó là CRLF, đã kết thúc dòng rồi, bỏ LF.
    private var lastWasCR = false
    /// Đang ở đầu luồng: 3 byte BOM (EF BB BF) nếu có thì bỏ.
    private var atStreamStart = true
    private var pendingBOM: [UInt8] = []

    // Phần đang ghép của frame hiện tại
    private var eventType = ""
    private var dataLines: [String] = []
    private var hasData = false
    private var frameID: String?

    public init() {}

    /// Đưa vào một byte. Trả về frame nếu byte này làm xong một frame.
    public mutating func push(_ byte: UInt8) -> SSEFrame? {
        if atStreamStart {
            let bom: [UInt8] = [0xEF, 0xBB, 0xBF]
            if byte == bom[pendingBOM.count] {
                pendingBOM.append(byte)
                if pendingBOM.count == bom.count {
                    atStreamStart = false
                    pendingBOM = []
                }
                return nil
            }
            // Không phải BOM: mấy byte giữ tạm là chữ thật, trả lại cho dòng
            atStreamStart = false
            lineBytes = pendingBOM
            pendingBOM = []
        }
        switch byte {
        case UInt8(ascii: "\n"):
            if lastWasCR {
                lastWasCR = false
                return nil
            }
            return endLine()
        case UInt8(ascii: "\r"):
            lastWasCR = true
            return endLine()
        default:
            lastWasCR = false
            lineBytes.append(byte)
            return nil
        }
    }

    /// Đưa vào nhiều byte (một gói mạng, hay cả câu trả lời trong test). Trả về mọi frame làm xong.
    public mutating func push(_ bytes: some Sequence<UInt8>) -> [SSEFrame] {
        var frames: [SSEFrame] = []
        for byte in bytes {
            if let frame = push(byte) { frames.append(frame) }
        }
        return frames
    }

    /// Đưa vào một dòng đã tách sẵn (không có ký tự xuống dòng ở cuối). Dòng trống thì kết thúc frame.
    public mutating func parse(line: String) -> SSEFrame? {
        if line.isEmpty { return dispatch() }
        if line.hasPrefix(":") { return nil }   // chú thích, ví dụ `: keepalive`

        let name: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            name = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.hasPrefix(" ") { value = value.dropFirst() }
        } else {
            name = Substring(line)
            value = ""
        }

        switch name {
        case "event":
            eventType = String(value)
        case "data":
            dataLines.append(String(value))
            hasData = true
        case "id":
            if !value.contains("\u{0}") {
                lastEventID = String(value)
                frameID = String(value)
            }
        case "retry":
            if !value.isEmpty, value.allSatisfy(\.isASCIIDigit), let milliseconds = Int(value) {
                retryMilliseconds = milliseconds
            }
        default:
            break   // tên lạ: chuẩn bảo bỏ qua
        }
        return nil
    }

    private mutating func endLine() -> SSEFrame? {
        let line = String(decoding: lineBytes, as: UTF8.self)
        lineBytes.removeAll(keepingCapacity: true)
        return parse(line: line)
    }

    /// Dòng trống: phát frame đang ghép (nếu có `data:`), rồi bắt đầu frame mới.
    private mutating func dispatch() -> SSEFrame? {
        defer {
            eventType = ""
            dataLines = []
            hasData = false
            frameID = nil
        }
        guard hasData else { return nil }
        return SSEFrame(
            event: eventType.isEmpty ? "message" : eventType,
            data: dataLines.joined(separator: "\n"),
            id: frameID
        )
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
