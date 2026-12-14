import Foundation
import Testing
@testable import CISnapshot

// Đọc/ghi PNG (Bài 22). Các file PNG 5×5 ở đây do một đoạn Python ngắn tạo ra (thư viện zlib thật),
// mỗi hàng dùng một bộ lọc khác nhau (None, Sub, Up, Average, Paeth), có thêm chunk tEXt để thử việc
// bỏ qua chunk phụ. Màu của pixel (x, y) theo công thức `expectedPixel` bên dưới.

private func expectedPixel(column: Int, row: Int) -> SnapshotImage.Pixel {
    SnapshotImage.Pixel(red: UInt8((column * 50 + row * 7) % 256),
                        green: UInt8((column * 13 + row * 60) % 256),
                        blue: UInt8((column * column * 9 + row * 31) % 256),
                        alpha: UInt8((255 - row * 20 - column * 3) % 256))
}

/// RGBA, bộ lọc của 5 hàng lần lượt 0, 1, 2, 3, 4.
private let rgbaPNG = """
iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAYAAACNbyblAAAADHRFWHRDb21tZW50AHRlc3RXYSvpAAAAU0lEQVR42mNgYGD4b8TL\
+SdFSuXnNPXAbydMJnxmZLeRfw0U/GvEKw3EukBs/5cJKPgGHTPzVdhFyKqKfJVVlQViNSDW/8oClgVqZwdqZ+eVB2MAPtciMV5t\
l7oAAAAASUVORK5CYII=
"""
/// RGB (không alpha), bộ lọc 4, 3, 2, 1, 0.
private let rgbPNG = """
iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAIAAAACDbGyAAAADHRFWHRDb21tZW50AHRlc3RXYSvpAAAAQ0lEQVR42mNhYGAw4uU0\
4pU24tU14rVnZreRl1UVkVWVlVVVk1XVZwLykRGj6JZYZPUMMh9q/P62NnAt2CR+9okKDwCn5Q9PQsSfPwAAAABJRU5ErkJggg==
"""
/// Xám, mỗi pixel là kênh đỏ của công thức, bộ lọc 1, 4.
private let grayPNG = "iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAAAAACoBHk5AAAADHRFWHRDb21tZW50AHRlc3RXYSvpAAAAFklEQVR42mNkMAICFnYQYORDYsuA2AAodALUqo/uywAAAABJRU5ErkJggg=="
/// Xám + alpha (kênh đỏ và alpha của công thức), bộ lọc 2, 3.
private let grayAlphaPNG = "iVBORw0KGgoAAAANSUhEUgAAAAUAAAAFCAQAAAAnZu5uAAAADHRFWHRDb21tZW50AHRlc3RXYSvpAAAAJElEQVR42mNi+G/0J+XntG8nPjOz58h+hUAm9jcwyMwXgUUUAODDGcVRLO+OAAAAAElFTkSuQmCC"

private func data(_ base64: String) throws -> Data {
    try #require(Data(base64Encoded: base64))
}

private func forEachPixel(of image: SnapshotImage, _ body: (Int, Int) -> Void) {
    for row in 0..<image.height {
        for column in 0..<image.width {
            body(column, row)
        }
    }
}

struct PNGDecodeTests {
    @Test func decodesRGBAWithEveryFilterType() throws {
        let image = try PNGCodec.decode(data(rgbaPNG))
        #expect(image.width == 5 && image.height == 5)
        forEachPixel(of: image) { column, row in
            #expect(image[column, row] == expectedPixel(column: column, row: row), "pixel (\(column), \(row))")
        }
    }

    @Test func decodesRGBAsOpaque() throws {
        let image = try PNGCodec.decode(data(rgbPNG))
        forEachPixel(of: image) { column, row in
            var expected = expectedPixel(column: column, row: row)
            expected.alpha = 255
            #expect(image[column, row] == expected, "pixel (\(column), \(row))")
        }
    }

    @Test func decodesGrayscale() throws {
        let image = try PNGCodec.decode(data(grayPNG))
        forEachPixel(of: image) { column, row in
            let gray = expectedPixel(column: column, row: row).red
            #expect(image[column, row] == .init(red: gray, green: gray, blue: gray), "pixel (\(column), \(row))")
        }
    }

    @Test func decodesGrayscaleWithAlpha() throws {
        let image = try PNGCodec.decode(data(grayAlphaPNG))
        forEachPixel(of: image) { column, row in
            let pixel = expectedPixel(column: column, row: row)
            #expect(image[column, row] == .init(red: pixel.red, green: pixel.red, blue: pixel.red, alpha: pixel.alpha))
        }
    }

    /// Bảng ví dụ tự tính theo định nghĩa: chọn giá trị gần `trái + trên − chéo` nhất, hoà thì ưu tiên trái, rồi trên.
    @Test(arguments: [
        (UInt8(10), UInt8(20), UInt8(10), UInt8(20)),   // ước lượng 20: trùng "trên"
        (UInt8(20), UInt8(10), UInt8(10), UInt8(20)),   // ước lượng 20: trùng "trái"
        (UInt8(10), UInt8(10), UInt8(10), UInt8(10)),   // hoà cả ba: lấy "trái"
        (UInt8(100), UInt8(200), UInt8(250), UInt8(100)), // ước lượng 50: "trái" gần nhất
        (UInt8(0), UInt8(0), UInt8(255), UInt8(0)),     // ước lượng −255: hoà trái/trên, lấy trái
    ])
    func paethPredictor(left: UInt8, above: UInt8, aboveLeft: UInt8, expected: UInt8) {
        #expect(PNGCodec.paeth(left: left, above: above, aboveLeft: aboveLeft) == expected)
    }
}

struct PNGEncodeTests {
    /// Ghi rồi đọc lại ra đúng từng byte, với ảnh có pixel trong suốt một phần.
    @Test func encodeThenDecodeIsLossless() throws {
        var image = try SnapshotImage(width: 7, height: 3, fill: .white)
        forEachPixel(of: image) { column, row in
            image[column, row] = expectedPixel(column: column, row: row)
        }
        #expect(try PNGCodec.decode(PNGCodec.encode(image)) == image)
    }

    /// Ảnh lớn hơn một khối không nén (65 535 byte): 200 × 100 × 4 = 80 000 byte.
    @Test func encodesImageLargerThanOneStoredBlock() throws {
        var image = try SnapshotImage(width: 200, height: 100, fill: .black)
        image[199, 99] = .init(red: 1, green: 2, blue: 3, alpha: 4)
        #expect(try PNGCodec.decode(PNGCodec.encode(image)) == image)
    }

    /// File ghi ra là PNG RGBA 8 bit hợp lệ: chữ ký, rồi IHDR khai báo đúng kích thước và kiểu màu.
    @Test func writesStandardHeader() throws {
        let png = try [UInt8](PNGCodec.encode(SnapshotImage(width: 3, height: 2, fill: .white)))
        #expect(Array(png.prefix(8)) == PNGCodec.signature)
        #expect(Array(png[12..<16]) == Array("IHDR".utf8))
        #expect(Array(png[16..<29]) == [0, 0, 0, 3, 0, 0, 0, 2, 8, 6, 0, 0, 0])
        #expect(Array(png.suffix(12)) == [0, 0, 0, 0] + Array("IEND".utf8) + [0xAE, 0x42, 0x60, 0x82])
    }
}

struct PNGErrorTests {
    @Test func rejectsNonPNG() {
        #expect(throws: SnapshotError.notPNG) { try PNGCodec.decode(Data("version https://git-lfs".utf8)) }
        #expect(throws: SnapshotError.notPNG) { try PNGCodec.decode(Data()) }
    }

    /// Đổi một byte trong dữ liệu của chunk: CRC không còn khớp.
    @Test func rejectsCorruptedChunk() throws {
        var bytes = try [UInt8](data(rgbaPNG))
        bytes[20] ^= 0x01   // trong dữ liệu của IHDR
        #expect(throws: SnapshotError.checksumMismatch("CRC-32 của chunk IHDR")) {
            try PNGCodec.decode(Data(bytes))
        }
    }

    @Test func rejectsTruncatedFile() throws {
        let bytes = try data(rgbaPNG)
        #expect(throws: SnapshotError.self) { try PNGCodec.decode(bytes.prefix(bytes.count - 20)) }
        #expect(throws: SnapshotError.truncatedPNG("hết file trước chunk IEND")) {
            try PNGCodec.decode(bytes.prefix(8))
        }
    }

    /// PNG 16 bit mỗi kênh: báo rõ là chưa hỗ trợ, không đọc sai màu.
    @Test func rejectsSixteenBitImages() throws {
        #expect(throws: SnapshotError.unsupportedPNG("16 bit mỗi kênh (chỉ hỗ trợ 8)")) {
            try PNGCodec.decode(Self.png(header: [0, 0, 0, 1, 0, 0, 0, 1, 16, 6, 0, 0, 0]))
        }
    }

    @Test func rejectsInterlacedImages() throws {
        #expect(throws: SnapshotError.unsupportedPNG("ảnh interlace (Adam7)")) {
            try PNGCodec.decode(Self.png(header: [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 1]))
        }
    }

    /// Kích thước khổng lồ (file hỏng hay cố ý): từ chối trước khi cấp phát bộ nhớ.
    @Test func rejectsHugeDimensions() throws {
        #expect(throws: SnapshotError.unsupportedPNG("kích thước 4294967295×1")) {
            try PNGCodec.decode(Self.png(header: [255, 255, 255, 255, 0, 0, 0, 1, 8, 6, 0, 0, 0]))
        }
    }

    /// PNG chỉ có IHDR và IEND, CRC đúng: đủ để thử phần đọc IHDR.
    private static func png(header: [UInt8]) -> Data {
        func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
            let typeBytes = Array(type.utf8)
            let crc = Checksum.crc32(typeBytes + body)
            let length = UInt32(body.count)
            return [UInt8(length >> 24), UInt8(length >> 16 & 0xFF), UInt8(length >> 8 & 0xFF), UInt8(length & 0xFF)]
                + typeBytes + body
                + [UInt8(crc >> 24), UInt8(crc >> 16 & 0xFF), UInt8(crc >> 8 & 0xFF), UInt8(crc & 0xFF)]
        }
        return Data(PNGCodec.signature + chunk("IHDR", header) + chunk("IEND", []))
    }
}

struct SnapshotImageTests {
    @Test func rejectsWrongByteCount() {
        #expect(throws: SnapshotError.invalidImageSize(width: 2, height: 2, byteCount: 15)) {
            try SnapshotImage(width: 2, height: 2, rgba: [UInt8](repeating: 0, count: 15))
        }
        #expect(throws: SnapshotError.self) { try SnapshotImage(width: 0, height: 1, rgba: []) }
    }

    /// Pixel (x, y) nằm ở byte (y × rộng + x) × 4.
    @Test func pixelsAreStoredRowByRow() throws {
        var image = try SnapshotImage(width: 3, height: 2, fill: .black)
        image[2, 1] = .init(red: 9, green: 8, blue: 7, alpha: 6)
        #expect(Array(image.rgba[20..<24]) == [9, 8, 7, 6])
        #expect(image[2, 1].green == 8)
    }
}
