import Foundation

// Bài 22: snapshot test (so ảnh với ảnh mẫu). Module CISnapshot là phần THUẦN của bộ so sánh ảnh:
// chỉ dùng Foundation, không SwiftUI, UIKit hay CoreGraphics, nên unit test chạy được cả trên
// Windows/Linux (`swift test`) với ảnh nhỏ tự tạo. Phần vẽ view thành ảnh (`ImageRenderer`) chỉ có
// trên Apple, nằm ở CIAppTests/ViewSnapshot.swift. Giải thích chung: docs/bai-22-snapshot-va-hieu-nang.md

/// Ảnh dạng điểm ảnh thô: mỗi pixel 4 byte đỏ, xanh lá, xanh dương, alpha (RGBA, 8 bit mỗi kênh).
///
/// Các pixel xếp theo hàng, hàng trên cùng trước, trong mỗi hàng từ trái sang phải. Pixel ở cột `x`,
/// hàng `y` bắt đầu ở byte `(y * width + x) * 4`.
public struct SnapshotImage: Equatable, Sendable {
    /// Một điểm ảnh. Mỗi kênh 0…255.
    public struct Pixel: Equatable, Sendable {
        public var red: UInt8
        public var green: UInt8
        public var blue: UInt8
        public var alpha: UInt8

        public init(red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8 = 255) {
            self.red = red
            self.green = green
            self.blue = blue
            self.alpha = alpha
        }

        public static let black = Pixel(red: 0, green: 0, blue: 0)
        public static let white = Pixel(red: 255, green: 255, blue: 255)
    }

    /// Ảnh lớn nhất đọc/tạo được, theo mỗi chiều: chặn file hỏng khai báo kích thước khổng lồ làm
    /// test cấp phát hàng chục GB bộ nhớ. Ảnh snapshot thật chỉ vài trăm tới vài nghìn pixel.
    public static let maxDimension = 16_384

    public let width: Int
    public let height: Int
    /// `width * height * 4` byte, thứ tự như mô tả ở trên.
    public private(set) var rgba: [UInt8]

    /// Tạo ảnh từ dữ liệu RGBA có sẵn (ví dụ đọc từ `CGContext`). Sai số byte thì báo lỗi.
    public init(width: Int, height: Int, rgba: [UInt8]) throws {
        guard (1...Self.maxDimension).contains(width), (1...Self.maxDimension).contains(height),
              rgba.count == width * height * 4
        else {
            throw SnapshotError.invalidImageSize(width: width, height: height, byteCount: rgba.count)
        }
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    /// Ảnh tô kín một màu. Dùng trong unit test để tạo ảnh nhỏ.
    public init(width: Int, height: Int, fill: Pixel) throws {
        let pixel = [fill.red, fill.green, fill.blue, fill.alpha]
        try self.init(width: width, height: height,
                      rgba: Array([[UInt8]](repeating: pixel, count: max(0, width * height)).joined()))
    }

    /// Đọc hoặc đổi một pixel. Toạ độ phải nằm trong ảnh.
    public subscript(column: Int, row: Int) -> Pixel {
        get {
            let start = offset(column: column, row: row)
            return Pixel(red: rgba[start], green: rgba[start + 1], blue: rgba[start + 2], alpha: rgba[start + 3])
        }
        set {
            let start = offset(column: column, row: row)
            rgba[start] = newValue.red
            rgba[start + 1] = newValue.green
            rgba[start + 2] = newValue.blue
            rgba[start + 3] = newValue.alpha
        }
    }

    private func offset(column: Int, row: Int) -> Int {
        precondition((0..<width).contains(column) && (0..<height).contains(row),
                     "Pixel (\(column), \(row)) nằm ngoài ảnh \(width)×\(height)")
        return (row * width + column) * 4
    }
}

/// Lỗi khi đọc, ghi hay so sánh ảnh snapshot. Thông báo viết sẵn tiếng Việt để in thẳng trong test.
public enum SnapshotError: Error, Equatable, CustomStringConvertible {
    /// Kích thước ảnh không hợp lệ, hoặc số byte không khớp `width * height * 4`.
    case invalidImageSize(width: Int, height: Int, byteCount: Int)
    /// File không bắt đầu bằng 8 byte chữ ký của PNG (có thể là file khác đặt nhầm đuôi .png).
    case notPNG
    /// File PNG bị cắt cụt hoặc thiếu phần bắt buộc.
    case truncatedPNG(String)
    /// Mã kiểm tra (CRC32 của chunk PNG, Adler-32 của zlib) không khớp: file bị hỏng.
    case checksumMismatch(String)
    /// PNG hợp lệ nhưng dùng kiểu mà bộ đọc nhỏ này không hỗ trợ (bảng màu, 16 bit, interlace…).
    case unsupportedPNG(String)
    /// Dữ liệu nén DEFLATE/zlib bị hỏng.
    case corruptCompressedData(String)
    /// Tên snapshot dùng làm tên file: chỉ cho chữ thường không dấu, số và dấu gạch ngang.
    case invalidSnapshotName(String)

    public var description: String {
        switch self {
        case .invalidImageSize(let width, let height, let byteCount):
            "Kích thước ảnh không hợp lệ: \(width)×\(height) với \(byteCount) byte"
        case .notPNG:
            "Không phải file PNG (sai 8 byte chữ ký đầu file)"
        case .truncatedPNG(let detail):
            "File PNG bị thiếu dữ liệu: \(detail)"
        case .checksumMismatch(let detail):
            "Mã kiểm tra không khớp, file bị hỏng: \(detail)"
        case .unsupportedPNG(let detail):
            "PNG kiểu này chưa hỗ trợ: \(detail)"
        case .corruptCompressedData(let detail):
            "Dữ liệu nén bị hỏng: \(detail)"
        case .invalidSnapshotName(let name):
            "Tên snapshot \"\(name)\" không hợp lệ: chỉ dùng chữ thường không dấu, số và dấu gạch ngang"
        }
    }
}
