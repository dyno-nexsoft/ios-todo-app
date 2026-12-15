// Giải nén DEFLATE (RFC 1951) bọc trong zlib (RFC 1950): dữ liệu điểm ảnh của PNG được nén bằng
// thuật toán này. Foundation trên Windows/Linux không có API giải nén công khai, nên tự viết.
//
// Cách làm theo `puff.c` của Mark Adler (tác giả zlib): bản giải nén "để đọc hiểu", ưu tiên dễ
// hiểu hơn tốc độ. Mã Huffman được giải từng bit một. Đủ nhanh cho ảnh snapshot vài trăm KB.
//
// Ý tưởng của DEFLATE, rất ngắn gọn:
// - Dữ liệu chia thành nhiều khối. Mỗi khối: không nén (chép thẳng), hoặc nén bằng mã Huffman.
// - Sau khi giải mã Huffman, mỗi ký hiệu là một byte thường (0…255), hoặc lệnh "chép lại `length`
//   byte bắt đầu từ `distance` byte trước đó" (LZ77): một hàng pixel giống hàng trên thì chỉ tốn vài bit.

/// Đọc từng bit của luồng DEFLATE. Các bit được xếp từ bit thấp tới bit cao trong mỗi byte.
struct BitReader {
    private let bytes: [UInt8]
    /// Byte tiếp theo chưa đọc vào `buffer`.
    private(set) var position: Int
    private var buffer: UInt32 = 0
    private var bufferedBits = 0

    init(_ bytes: [UInt8], position: Int = 0) {
        self.bytes = bytes
        self.position = position
    }

    /// Đọc `count` bit (0…16), bit đọc trước là bit thấp của kết quả.
    mutating func bits(_ count: Int) throws -> Int {
        var value = buffer
        while bufferedBits < count {
            guard position < bytes.count else {
                throw SnapshotError.corruptCompressedData("hết dữ liệu giữa chừng")
            }
            value |= UInt32(bytes[position]) << UInt32(bufferedBits)
            position += 1
            bufferedBits += 8
        }
        buffer = value >> UInt32(count)
        bufferedBits -= count
        return Int(value & ((UInt32(1) << UInt32(count)) &- 1))
    }

    /// Bỏ các bit còn lại của byte đang đọc dở: khối không nén bắt đầu ở đầu một byte.
    /// `bits` chỉ nạp thêm byte khi cần, nên số bit còn dư luôn ít hơn 8 (thuộc byte vừa đọc).
    mutating func alignToByte() {
        buffer = 0
        bufferedBits = 0
    }

    /// Đọc `count` byte nguyên (sau `alignToByte`).
    mutating func readBytes(_ count: Int) throws -> ArraySlice<UInt8> {
        guard count <= bytes.count - position else {
            throw SnapshotError.corruptCompressedData("khối không nén dài hơn dữ liệu còn lại")
        }
        defer { position += count }
        return bytes[position..<(position + count)]
    }
}

/// Bảng giải mã Huffman dạng "chuẩn tắc" (canonical): chỉ cần biết độ dài mã của từng ký hiệu.
struct Huffman {
    static let maxBits = 15
    /// `counts[n]`: số ký hiệu có mã dài `n` bit.
    private var counts: [Int]
    /// Các ký hiệu, xếp theo độ dài mã rồi theo giá trị ký hiệu.
    private var symbols: [Int]
    /// > 0: bộ mã chưa dùng hết các mã có thể (thiếu); < 0: thừa mã, không hợp lệ; 0: vừa đủ.
    let unusedCodes: Int

    init(lengths: ArraySlice<Int>) {
        var counts = [Int](repeating: 0, count: Self.maxBits + 1)
        for length in lengths { counts[length] += 1 }

        // Mỗi độ dài thêm 1 bit thì số mã có thể gấp đôi; trừ đi số mã đã dùng ở độ dài đó.
        var unused = 1
        for length in 1...Self.maxBits {
            unused = unused * 2 - counts[length]
            if unused < 0 { break }
        }
        if counts[0] == lengths.count { unused = 0 }   // không ký hiệu nào: hợp lệ nhưng không giải được gì

        // Vị trí đầu tiên của từng độ dài trong `symbols`
        var offsets = [Int](repeating: 0, count: Self.maxBits + 2)
        for length in 1...Self.maxBits {
            offsets[length + 1] = offsets[length] + counts[length]
        }
        var symbols = [Int](repeating: 0, count: lengths.count)
        for (symbol, length) in lengths.enumerated() where length != 0 {
            symbols[offsets[length]] = symbol
            offsets[length] += 1
        }
        self.counts = counts
        self.symbols = symbols
        unusedCodes = unused
    }

    init(lengths: [Int]) {
        self.init(lengths: lengths[...])
    }

    /// Đọc từng bit cho tới khi khớp một mã. Mã Huffman được ghi từ bit cao xuống bit thấp.
    func decode(_ reader: inout BitReader) throws -> Int {
        var code = 0    // các bit đã đọc
        var first = 0   // mã đầu tiên có độ dài hiện tại
        var index = 0   // vị trí trong `symbols` của mã đầu tiên có độ dài hiện tại
        for length in 1...Self.maxBits {
            code |= try reader.bits(1)
            let count = counts[length]
            if code - first < count {
                return symbols[index + code - first]
            }
            index += count
            first = (first + count) << 1
            code <<= 1
        }
        throw SnapshotError.corruptCompressedData("mã Huffman không hợp lệ")
    }
}

enum Inflate {
    // Bảng của RFC 1951 mục 3.2.5: ký hiệu 257…285 là độ dài, 0…29 là khoảng cách. Mỗi giá trị có
    // giá trị gốc và số bit phụ đọc thêm để cộng vào.
    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
                                     35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtraBits = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
                                          3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
                                       257, 385, 513, 769, 1_025, 1_537, 2_049, 3_073, 4_097, 6_145,
                                       8_193, 12_289, 16_385, 24_577]
    private static let distanceExtraBits = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
                                            7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    /// Thứ tự đọc độ dài của "mã cho độ dài mã" trong khối Huffman động.
    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    /// Bộ mã cố định của khối loại 1 (RFC 1951 mục 3.2.6), không cần đọc từ dữ liệu.
    private static let fixedLiteralLength = Huffman(
        lengths: [Int](repeating: 8, count: 144) + [Int](repeating: 9, count: 112)
            + [Int](repeating: 7, count: 24) + [Int](repeating: 8, count: 8)
    )
    private static let fixedDistance = Huffman(lengths: [Int](repeating: 5, count: 30))

    /// Giải nén luồng zlib: 2 byte đầu, dữ liệu DEFLATE, rồi 4 byte Adler-32 của dữ liệu gốc.
    /// - Parameter expectedSize: kích thước dự kiến (để cấp phát một lần), không bắt buộc đúng.
    static func zlibDecompress(_ bytes: [UInt8], expectedSize: Int = 0) throws -> [UInt8] {
        guard bytes.count >= 6 else { throw SnapshotError.corruptCompressedData("luồng zlib quá ngắn") }
        let method = bytes[0], flags = bytes[1]
        guard method & 0x0F == 8, (Int(method) << 8 | Int(flags)) % 31 == 0 else {
            throw SnapshotError.corruptCompressedData("2 byte đầu không phải zlib/DEFLATE")
        }
        guard flags & 0x20 == 0 else {
            throw SnapshotError.unsupportedPNG("zlib dùng từ điển định sẵn (FDICT)")
        }

        var reader = BitReader(bytes, position: 2)
        let output = try inflate(&reader, expectedSize: expectedSize)

        // Sau khối cuối cùng, Adler-32 nằm ở 4 byte nguyên tiếp theo (các bit thừa là bit đệm).
        let end = reader.position
        guard end + 4 <= bytes.count else { throw SnapshotError.truncatedPNG("thiếu Adler-32 cuối luồng zlib") }
        let stored = bytes[end..<(end + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard stored == Checksum.adler32(output) else {
            throw SnapshotError.checksumMismatch("Adler-32 của dữ liệu ảnh")
        }
        return output
    }

    /// Giải nén các khối DEFLATE cho tới hết khối cuối.
    static func inflate(_ reader: inout BitReader, expectedSize: Int = 0) throws -> [UInt8] {
        var output: [UInt8] = []
        output.reserveCapacity(expectedSize)
        var isLastBlock = false
        while !isLastBlock {
            isLastBlock = try reader.bits(1) == 1
            switch try reader.bits(2) {
            case 0:
                try copyStoredBlock(&reader, into: &output)
            case 1:
                try decodeBlock(&reader, literalLength: fixedLiteralLength, distance: fixedDistance, into: &output)
            case 2:
                let (literalLength, distance) = try readDynamicCodes(&reader)
                try decodeBlock(&reader, literalLength: literalLength, distance: distance, into: &output)
            default:
                throw SnapshotError.corruptCompressedData("loại khối DEFLATE không hợp lệ (3)")
            }
        }
        return output
    }

    /// Khối loại 0: LEN, NLEN (= LEN đảo bit, để kiểm tra), rồi LEN byte chép thẳng.
    private static func copyStoredBlock(_ reader: inout BitReader, into output: inout [UInt8]) throws {
        reader.alignToByte()
        let header = try reader.readBytes(4)
        let length = Int(header[header.startIndex]) | Int(header[header.startIndex + 1]) << 8
        let check = Int(header[header.startIndex + 2]) | Int(header[header.startIndex + 3]) << 8
        guard length == ~check & 0xFFFF else {
            throw SnapshotError.corruptCompressedData("độ dài khối không nén sai (LEN ≠ ~NLEN)")
        }
        try output.append(contentsOf: reader.readBytes(length))
    }

    /// Giải mã một khối nén Huffman cho tới ký hiệu 256 (hết khối).
    private static func decodeBlock(
        _ reader: inout BitReader,
        literalLength: Huffman,
        distance: Huffman,
        into output: inout [UInt8]
    ) throws {
        while true {
            let symbol = try literalLength.decode(&reader)
            if symbol < 256 {
                output.append(UInt8(symbol))   // byte thường
                continue
            }
            if symbol == 256 { return }        // hết khối

            // Lệnh chép lại: độ dài rồi khoảng cách
            let lengthIndex = symbol - 257
            guard lengthIndex < lengthBase.count else {
                throw SnapshotError.corruptCompressedData("ký hiệu độ dài không hợp lệ (\(symbol))")
            }
            let length = try lengthBase[lengthIndex] + reader.bits(lengthExtraBits[lengthIndex])
            let distanceIndex = try distance.decode(&reader)
            guard distanceIndex < distanceBase.count else {
                throw SnapshotError.corruptCompressedData("ký hiệu khoảng cách không hợp lệ (\(distanceIndex))")
            }
            let back = try distanceBase[distanceIndex] + reader.bits(distanceExtraBits[distanceIndex])
            guard back <= output.count else {
                throw SnapshotError.corruptCompressedData("chép lại từ trước đầu dữ liệu")
            }
            // Chép từng byte: đoạn chép có thể chồng lên chính nó (khoảng cách 1 = lặp lại một byte).
            let start = output.count - back
            for offset in 0..<length {
                output.append(output[start + offset])
            }
        }
    }

    /// Khối loại 2: đọc bộ mã Huffman ghi ở đầu khối.
    ///
    /// Độ dài mã của từng ký hiệu lại được nén bằng một bộ mã Huffman nhỏ (19 ký hiệu) và các lệnh
    /// lặp: 16 = lặp độ dài trước 3–6 lần, 17 = 3–10 số 0, 18 = 11–138 số 0.
    private static func readDynamicCodes(_ reader: inout BitReader) throws -> (Huffman, Huffman) {
        let literalCount = try reader.bits(5) + 257
        let distanceCount = try reader.bits(5) + 1
        let codeLengthCount = try reader.bits(4) + 4
        guard literalCount <= 286, distanceCount <= 30 else {
            throw SnapshotError.corruptCompressedData("số mã trong khối Huffman động quá lớn")
        }

        var codeLengthLengths = [Int](repeating: 0, count: 19)
        for index in 0..<codeLengthCount {
            codeLengthLengths[codeLengthOrder[index]] = try reader.bits(3)
        }
        let codeLengthCode = Huffman(lengths: codeLengthLengths)
        guard codeLengthCode.unusedCodes == 0 else {
            throw SnapshotError.corruptCompressedData("bộ mã độ dài không đầy đủ")
        }

        let lengths = try readCodeLengths(&reader, using: codeLengthCode, count: literalCount + distanceCount)
        guard lengths[256] != 0 else {
            throw SnapshotError.corruptCompressedData("khối không có mã kết thúc (256)")
        }
        let literalLength = Huffman(lengths: lengths[0..<literalCount])
        let distance = Huffman(lengths: lengths[literalCount...])
        // Bộ mã thiếu (chưa dùng hết các mã có thể) chỉ được phép khi nó chỉ có một mã dài 1 bit.
        guard isAcceptable(literalLength, lengths: lengths[0..<literalCount]),
              isAcceptable(distance, lengths: lengths[literalCount...])
        else {
            throw SnapshotError.corruptCompressedData("bộ mã Huffman không hợp lệ")
        }
        return (literalLength, distance)
    }

    private static func readCodeLengths(_ reader: inout BitReader, using code: Huffman, count: Int) throws -> [Int] {
        var lengths: [Int] = []
        lengths.reserveCapacity(count)
        while lengths.count < count {
            let symbol = try code.decode(&reader)
            let value: Int
            let repeatCount: Int
            switch symbol {
            case 0...15:
                lengths.append(symbol)
                continue
            case 16:
                guard let previous = lengths.last else {
                    throw SnapshotError.corruptCompressedData("lệnh lặp độ dài ở đầu danh sách")
                }
                value = previous
                repeatCount = try 3 + reader.bits(2)
            case 17:
                value = 0
                repeatCount = try 3 + reader.bits(3)
            default:
                value = 0
                repeatCount = try 11 + reader.bits(7)
            }
            guard lengths.count + repeatCount <= count else {
                throw SnapshotError.corruptCompressedData("lệnh lặp vượt quá số độ dài cần đọc")
            }
            lengths.append(contentsOf: repeatElement(value, count: repeatCount))
        }
        return lengths
    }

    private static func isAcceptable(_ code: Huffman, lengths: ArraySlice<Int>) -> Bool {
        if code.unusedCodes == 0 { return true }
        if code.unusedCodes < 0 { return false }
        // Thiếu mã: chỉ chấp nhận khi mọi ký hiệu dài 0 hoặc 1 bit, tức chỉ có một mã 1 bit (như puff.c).
        return lengths.allSatisfy { $0 <= 1 }
    }
}
