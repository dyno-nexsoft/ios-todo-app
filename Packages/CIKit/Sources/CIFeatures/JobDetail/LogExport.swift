import Foundation

// Phần thuần của việc xuất log (tên file, nội dung). Cách SwiftUI chia sẻ nó (`Transferable`)
// nằm ở LogExport+Transferable.swift: CoreTransferable chỉ có trên Apple, còn file này
// được `swift test` biên dịch trên Windows/Linux.

/// Log của một job, xuất thành file `.txt` để chia sẻ (Bài 17).
///
/// Chỉ chứa chữ của log và số job, KHÔNG có địa chỉ máy chủ hay API key: file đã gửi đi
/// (tin nhắn, AirDrop, Lưu vào Tệp) thì nằm lại ở nơi nhận, app không thu hồi được.
public struct LogExport: Equatable, Sendable {
    public let jobID: String
    /// Số lần chạy ("#107"), để đặt tên file. Máy chủ không trả thì dùng mã job.
    public let runNumber: Int?
    /// Log đang hiện trên màn hình (đã bỏ mã màu ANSI, xem `LogBuffer`).
    public let text: String

    public init(jobID: String, runNumber: Int?, text: String) {
        self.jobID = jobID
        self.runNumber = runNumber
        self.text = text
    }

    /// "log-job-107.txt", hoặc "log-j-demo-107.txt" khi không có số lần chạy.
    public var fileName: String {
        let name = runNumber.map { "job-\($0)" } ?? Self.safeFileName(jobID)
        return "log-\(name).txt"
    }

    /// Nội dung file: log nguyên văn, kết thúc bằng một dấu xuống dòng như file văn bản thông thường.
    public var content: String {
        text.isEmpty || text.hasSuffix("\n") ? text : text + "\n"
    }

    /// Nội dung dạng byte UTF-8 (log có chữ tiếng Việt, emoji).
    public var data: Data { Data(content.utf8) }

    /// Chỉ giữ chữ cái, chữ số ASCII, "-" và "_"; ký tự khác ("/", ":", khoảng trắng…) thành "-".
    /// Mã job do máy chủ đặt, có thể chứa ký tự không hợp lệ trong tên file.
    static func safeFileName(_ text: String) -> String {
        let safe = String(text.map { character in
            character.isASCII && (character.isLetter || character.isNumber || "-_".contains(character))
                ? character : "-"
        })
        return safe.isEmpty ? "job" : safe
    }
}
