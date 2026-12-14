import Foundation
import Testing
@testable import CISnapshot

// Giải nén DEFLATE/zlib và mã kiểm tra (Bài 22). Dữ liệu nén ở đây do thư viện zlib thật tạo ra
// (Python `zlib.compress`), không phải do chính code của ta: nếu chỉ thử "nén rồi giải nén" bằng code
// của mình, hai lỗi đối xứng nhau sẽ không bao giờ bị phát hiện.

/// Văn bản 2 572 byte, chọn từ ngẫu nhiên giả bằng cùng công thức LCG với đoạn Python đã tạo dữ liệu nén.
private func pseudoRandomLog() -> [UInt8] {
    let words = ["build", "test", "ok", "failed", "NotesKit", "iPhone", "swift", "compile", "link",
                 "archive", "0x1F", "warning:", "error:", "sync", "main"]
    var seed = 12_345
    var text = ""
    for _ in 0..<400 {
        seed = (seed * 1_103_515_245 + 12_345) % (1 << 31)
        text += words[seed % words.count] + (seed % 7 == 0 ? "\n" : " ")
    }
    return Array(text.utf8)
}

/// `zlib.compress(pseudoRandomLog(), 9)`: một khối Huffman ĐỘNG (loại 2).
private let dynamicHuffmanZlib = """
eNp1VluS00AM/NcpfAT43QPwQxXFFULWy05t1qYcw8LtsVuPUcvOjz3xSBqp1a3JOt7XoX1/nadx+Dav4/1rW4dbm97wkPdLm4br\
/P6r3UZ5uWzPZ7ee3+SyXF/bn9ENwnDdg7L1x2WZ2vTzaXf78bvdnvsX9zJLD3r/N12HT38/f9lcBkRUv8gSe+YEY85/d4kMUccW\
5/7RXlb8kvjliYTxthOhvLTIFqeOyzIvT3qOrTenOX4gUwkfZIfHZqJVIIwH3zApxR/gErd1RMIC0OSs9AB8rhg7XDAHJrESFHMo\
1xz0JQ6LPArML82EAnuzFXpsYSmpw0AqbSmTBKnGwccFInQ0Mj2ixfNJibXXwQMr2h0MXpwA7Hpb8Q2rDHDqdFGYFIIQXoiNR5gn\
cIg4+snz7ZBRGlEfFLEhYJvUF5wQlrFAGkylvUxSuB+f8QEWRa+cB9dmLWb6WPwOOMpJWNjJPpiwzWOH9K8JygPmYN4ZAYGh5dQB\
y/HDF5EPckj9P08owFAmaOt20HLRhylEzS1jlOaidFoGcpKScqrHpPfuMaeFy1Q5sg65/hQlOpyGrgbFyuo0h+is9zJx2WPSsE4a\
1w2lHZYPriVLH6dXEw0UtZvyc6JHGttGUYGxJqyyKhT72TrNTcUnUjKN80If9DNfzkWkyiq/OPvDYmaS4az6D8Ds6uXthzGniY+p\
G7kKexHep6oRUqUwvbbbkLR5hlfpRxlC/apViI5tJYFYOeUK8NgsUgwQC076Og4cIra9TlTRL8LwNAMaBPUuLbrpo7iLmLruY/Q/\
cbyZwQ==
"""

/// 40 dòng "Dong n: Compiling NotesKit (iPhone) ... ok", nén bằng zlib với `strategy=Z_FIXED`:
/// khối Huffman CỐ ĐỊNH (loại 1), 2 byte đầu 78 01.
private let fixedHuffmanZlib = "eAFzyc9LVzCwUnDOzy3IzMkEcvzyS1KLvTNLFDQyAzLy81I1FfT09BTys7lcQErNiVdqSLxSC+KVGhGv1JJ4pcYkeIuE0DIhwVgSgsuUBGNJCC8z4pWOppjRFDOaYkZTzMCnGAAWvCSA"

private func base64(_ text: String) throws -> [UInt8] {
    try [UInt8](#require(Data(base64Encoded: text)))
}

struct ChecksumTests {
    /// Giá trị kiểm tra chuẩn: CRC-32 của "123456789" là CBF43926 (trong mọi tài liệu về CRC-32).
    @Test func crc32MatchesKnownValue() {
        #expect(Checksum.crc32(Array("123456789".utf8)) == 0xCBF4_3926)
        #expect(Checksum.crc32([]) == 0)
    }

    /// Tính nối tiếp nhiều đoạn bằng `initial` ra cùng kết quả với tính một lần.
    @Test func crc32CanContinueFromPreviousValue() {
        let first = Checksum.crc32(Array("12345".utf8))
        #expect(Checksum.crc32(Array("6789".utf8), initial: first) == 0xCBF4_3926)
    }

    /// Ví dụ trong bài Wikipedia về Adler-32: "Wikipedia" → 11E60398.
    @Test func adler32MatchesKnownValue() {
        #expect(Checksum.adler32(Array("Wikipedia".utf8)) == 0x11E6_0398)
        #expect(Checksum.adler32([]) == 1)
    }

    /// Dữ liệu dài hơn 5 552 byte (chỗ thuật toán chia lấy dư giữa chừng): so với công thức gốc.
    @Test func adler32HandlesLongInput() {
        let bytes = (0..<20_000).map { UInt8($0 % 251) }
        var sumA: UInt32 = 1
        var sumB: UInt32 = 0
        for byte in bytes {
            sumA = (sumA + UInt32(byte)) % 65_521
            sumB = (sumB + sumA) % 65_521
        }
        #expect(Checksum.adler32(bytes) == sumB << 16 | sumA)
    }
}

struct InflateTests {
    @Test func decodesDynamicHuffmanBlockFromRealZlib() throws {
        let compressed = try base64(dynamicHuffmanZlib)
        #expect((compressed[2] >> 1) & 3 == 2, "dữ liệu thử phải là khối Huffman động")
        #expect(try Inflate.zlibDecompress(compressed) == pseudoRandomLog())
    }

    @Test func decodesFixedHuffmanBlockFromRealZlib() throws {
        let compressed = try base64(fixedHuffmanZlib)
        #expect((compressed[2] >> 1) & 3 == 1, "dữ liệu thử phải là khối Huffman cố định")
        let expected = (0..<40).map { "Dong \($0 * 7 % 13): Compiling NotesKit (iPhone) ... ok\n" }.joined()
        #expect(try Inflate.zlibDecompress(compressed) == Array(expected.utf8))
    }

    /// Nhiều khối không nén (mỗi khối tối đa 65 535 byte), kể cả dữ liệu rỗng.
    @Test(arguments: [0, 1, 65_535, 65_536, 140_000])
    func storedBlocksRoundTrip(size: Int) throws {
        let bytes = (0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 / 256) }
        #expect(try Inflate.zlibDecompress(Zlib.storedBlocks(bytes)) == bytes)
    }

    /// Bản nén của nền tảng đang chạy (Apple: `NSData.compressed`, nơi khác: khối không nén).
    @Test func platformCompressionRoundTrip() throws {
        let bytes = pseudoRandomLog() + [UInt8](repeating: 7, count: 10_000)
        #expect(try Inflate.zlibDecompress(Zlib.compress(bytes)) == bytes)
    }

    @Test func rejectsWrongAdler32() throws {
        var compressed = try base64(fixedHuffmanZlib)
        compressed[compressed.count - 1] ^= 0xFF
        #expect(throws: SnapshotError.checksumMismatch("Adler-32 của dữ liệu ảnh")) {
            try Inflate.zlibDecompress(compressed)
        }
    }

    @Test func rejectsNonZlibHeader() {
        #expect(throws: SnapshotError.corruptCompressedData("2 byte đầu không phải zlib/DEFLATE")) {
            try Inflate.zlibDecompress([0x12, 0x34, 0, 0, 0, 0])
        }
    }

    /// Dữ liệu bị cắt cụt: báo lỗi, không đọc tràn mảng.
    @Test func rejectsTruncatedStream() throws {
        let compressed = try base64(dynamicHuffmanZlib)
        #expect(throws: SnapshotError.self) {
            try Inflate.zlibDecompress(Array(compressed.prefix(compressed.count / 2)))
        }
    }

    /// Khối loại 3 không tồn tại trong DEFLATE.
    @Test func rejectsReservedBlockType() {
        // 78 01 rồi byte 0b0000_0111: khối cuối (bit 1), loại 3 (bit 2–3)
        #expect(throws: SnapshotError.corruptCompressedData("loại khối DEFLATE không hợp lệ (3)")) {
            try Inflate.zlibDecompress([0x78, 0x01, 0x07, 0, 0, 0, 0, 0])
        }
    }

    @Test func bitReaderReadsLeastSignificantBitFirst() throws {
        var reader = BitReader([0b1010_1100, 0b0000_0001])
        #expect(try reader.bits(2) == 0b00)
        #expect(try reader.bits(3) == 0b011)
        #expect(try reader.bits(4) == 0b1101)   // 3 bit cao của byte đầu + bit thấp của byte sau
        #expect(throws: SnapshotError.self) { try reader.bits(8) }
    }
}
