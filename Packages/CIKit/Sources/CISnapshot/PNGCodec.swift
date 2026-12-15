import Foundation

/// Đọc và ghi file PNG, viết bằng Swift thuần (đặc tả: https://www.w3.org/TR/png-3/).
///
/// Một file PNG gồm 8 byte chữ ký, rồi các "chunk": 4 byte độ dài, 4 chữ cái tên, dữ liệu, 4 byte
/// CRC-32. Ba chunk bắt buộc: IHDR (kích thước, kiểu màu), IDAT (điểm ảnh, nén zlib), IEND (hết file).
///
/// Chỉ hỗ trợ đúng phần cần cho snapshot test: 8 bit mỗi kênh, kiểu màu xám, xám + alpha, RGB, RGBA,
/// không interlace. Ảnh mẫu do chính `encode` ghi ra nên luôn thuộc các kiểu này. Kiểu khác (bảng
/// màu, 16 bit…) thì báo lỗi rõ ràng thay vì đọc sai.
public enum PNGCodec {
    static let signature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]

    // MARK: - Đọc

    /// Thông tin trong chunk IHDR.
    private struct Header {
        let width: Int
        let height: Int
        /// Số byte của một pixel trong dữ liệu ảnh: 1 (xám), 2 (xám + alpha), 3 (RGB), 4 (RGBA).
        let channels: Int
    }

    public static func decode(_ data: Data) throws -> SnapshotImage {
        let bytes = [UInt8](data)
        guard bytes.count >= signature.count, Array(bytes[0..<signature.count]) == signature else {
            throw SnapshotError.notPNG
        }

        var header: Header?
        var compressed: [UInt8] = []
        var offset = signature.count
        var reachedEnd = false
        while !reachedEnd {
            let chunk = try readChunk(bytes, at: &offset)
            switch chunk.type {
            case "IHDR":
                header = try readHeader(chunk.data)
            case "IDAT":
                compressed.append(contentsOf: chunk.data)
            case "IEND":
                reachedEnd = true
            case "PLTE":
                throw SnapshotError.unsupportedPNG("ảnh dùng bảng màu (PLTE)")
            default:
                // Chữ cái đầu viết hoa = chunk bắt buộc phải hiểu; viết thường = có thể bỏ qua (sRGB, tEXt…).
                if chunk.type.first?.isUppercase == true {
                    throw SnapshotError.unsupportedPNG("chunk bắt buộc lạ \(chunk.type)")
                }
            }
        }
        guard let header else { throw SnapshotError.truncatedPNG("không có chunk IHDR") }
        guard !compressed.isEmpty else { throw SnapshotError.truncatedPNG("không có chunk IDAT") }

        let rowBytes = header.width * header.channels
        let filtered = try Inflate.zlibDecompress(compressed, expectedSize: header.height * (rowBytes + 1))
        guard filtered.count == header.height * (rowBytes + 1) else {
            throw SnapshotError.truncatedPNG("dữ liệu ảnh có \(filtered.count) byte, cần \(header.height * (rowBytes + 1))")
        }
        let raw = try unfilter(filtered, height: header.height, rowBytes: rowBytes, bytesPerPixel: header.channels)
        return try SnapshotImage(width: header.width, height: header.height,
                                 rgba: expandToRGBA(raw, channels: header.channels))
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: Int) -> Int {
        bytes[offset..<(offset + 4)].reduce(0) { $0 << 8 | Int($1) }
    }

    private static func readChunk(_ bytes: [UInt8], at offset: inout Int) throws -> (type: String, data: ArraySlice<UInt8>) {
        guard bytes.count - offset >= 12 else { throw SnapshotError.truncatedPNG("hết file trước chunk IEND") }
        let length = readUInt32(bytes, at: offset)
        let typeStart = offset + 4
        let dataStart = offset + 8
        guard length <= bytes.count - dataStart - 4 else {
            throw SnapshotError.truncatedPNG("chunk dài hơn phần còn lại của file")
        }
        let type = String(decoding: bytes[typeStart..<dataStart], as: UTF8.self)
        let dataEnd = dataStart + length
        // CRC tính trên tên chunk và dữ liệu (không gồm 4 byte độ dài)
        guard readUInt32(bytes, at: dataEnd) == Int(Checksum.crc32(bytes[typeStart..<dataEnd])) else {
            throw SnapshotError.checksumMismatch("CRC-32 của chunk \(type)")
        }
        offset = dataEnd + 4
        return (type, bytes[dataStart..<dataEnd])
    }

    private static func readHeader(_ data: ArraySlice<UInt8>) throws -> Header {
        guard data.count == 13 else { throw SnapshotError.truncatedPNG("chunk IHDR phải dài 13 byte") }
        let bytes = Array(data)
        let width = readUInt32(bytes, at: 0)
        let height = readUInt32(bytes, at: 4)
        let bitDepth = bytes[8], colorType = bytes[9], interlace = bytes[12]
        guard (1...SnapshotImage.maxDimension).contains(width), (1...SnapshotImage.maxDimension).contains(height) else {
            throw SnapshotError.unsupportedPNG("kích thước \(width)×\(height)")
        }
        guard bitDepth == 8 else { throw SnapshotError.unsupportedPNG("\(bitDepth) bit mỗi kênh (chỉ hỗ trợ 8)") }
        guard bytes[10] == 0, bytes[11] == 0 else { throw SnapshotError.unsupportedPNG("cách nén/lọc lạ") }
        guard interlace == 0 else { throw SnapshotError.unsupportedPNG("ảnh interlace (Adam7)") }
        let channels: Int
        switch colorType {
        case 0: channels = 1   // xám
        case 2: channels = 3   // RGB
        case 4: channels = 2   // xám + alpha
        case 6: channels = 4   // RGBA
        default: throw SnapshotError.unsupportedPNG("kiểu màu \(colorType)")
        }
        return Header(width: width, height: height, channels: channels)
    }

    /// Bỏ "bộ lọc" của từng hàng (đặc tả PNG mục 7.3, 9).
    ///
    /// Trước khi nén, mỗi hàng được thay bằng hiệu số so với pixel bên trái / hàng trên, để dữ liệu có
    /// nhiều số 0 và nén tốt hơn. Byte đầu mỗi hàng cho biết hàng đó dùng bộ lọc nào (0…4).
    static func unfilter(_ filtered: [UInt8], height: Int, rowBytes: Int, bytesPerPixel: Int) throws -> [UInt8] {
        var output = [UInt8](repeating: 0, count: height * rowBytes)
        for row in 0..<height {
            let filter = filtered[row * (rowBytes + 1)]
            let source = row * (rowBytes + 1) + 1
            let start = row * rowBytes
            for column in 0..<rowBytes {
                let left = column >= bytesPerPixel ? output[start + column - bytesPerPixel] : 0
                let above = row > 0 ? output[start + column - rowBytes] : 0
                let aboveLeft = row > 0 && column >= bytesPerPixel ? output[start + column - rowBytes - bytesPerPixel] : 0
                let predicted: UInt8
                switch filter {
                case 0: predicted = 0                                          // None
                case 1: predicted = left                                       // Sub
                case 2: predicted = above                                      // Up
                case 3: predicted = UInt8((Int(left) + Int(above)) / 2)        // Average
                case 4: predicted = paeth(left: left, above: above, aboveLeft: aboveLeft)
                default: throw SnapshotError.corruptCompressedData("bộ lọc hàng không hợp lệ (\(filter))")
                }
                output[start + column] = filtered[source + column] &+ predicted
            }
        }
        return output
    }

    /// Bộ lọc Paeth: đoán bằng pixel (trái, trên, chéo trên-trái) gần với `trái + trên − chéo` nhất.
    static func paeth(left: UInt8, above: UInt8, aboveLeft: UInt8) -> UInt8 {
        let estimate = Int(left) + Int(above) - Int(aboveLeft)
        let distanceLeft = abs(estimate - Int(left))
        let distanceAbove = abs(estimate - Int(above))
        let distanceAboveLeft = abs(estimate - Int(aboveLeft))
        if distanceLeft <= distanceAbove, distanceLeft <= distanceAboveLeft { return left }
        if distanceAbove <= distanceAboveLeft { return above }
        return aboveLeft
    }

    private static func expandToRGBA(_ raw: [UInt8], channels: Int) -> [UInt8] {
        if channels == 4 { return raw }
        var rgba: [UInt8] = []
        rgba.reserveCapacity(raw.count / channels * 4)
        var index = 0
        while index < raw.count {
            switch channels {
            case 1: rgba += [raw[index], raw[index], raw[index], 255]
            case 2: rgba += [raw[index], raw[index], raw[index], raw[index + 1]]
            default: rgba += [raw[index], raw[index + 1], raw[index + 2], 255]
            }
            index += channels
        }
        return rgba
    }

    // MARK: - Ghi

    /// Ghi ảnh thành PNG RGBA 8 bit, không interlace, mọi hàng dùng bộ lọc 0 (không lọc).
    ///
    /// Trên Apple, dữ liệu được nén bằng `NSData.compressed(using: .zlib)` (ảnh giao diện nhiều mảng
    /// màu phẳng nên nén còn khoảng 2–5%). Trên Windows/Linux Foundation không có hàm nén đó, nên dùng
    /// khối "không nén" của DEFLATE: file to hơn nhưng vẫn là PNG hợp lệ. Chỉ unit test chạy ở đó.
    public static func encode(_ image: SnapshotImage) -> Data {
        let rowBytes = image.width * 4
        var filtered: [UInt8] = []
        filtered.reserveCapacity(image.height * (rowBytes + 1))
        for row in 0..<image.height {
            filtered.append(0)   // bộ lọc None
            filtered += image.rgba[(row * rowBytes)..<((row + 1) * rowBytes)]
        }

        var header: [UInt8] = []
        header += bigEndian(UInt32(image.width))
        header += bigEndian(UInt32(image.height))
        header += [8, 6, 0, 0, 0]   // 8 bit, RGBA, nén DEFLATE, bộ lọc chuẩn, không interlace

        var png = signature
        appendChunk("IHDR", header, to: &png)
        // sRGB: các con số là màu sRGB (ảnh được vẽ vào bối cảnh sRGB), trình xem ảnh hiện đúng màu
        appendChunk("sRGB", [0], to: &png)
        appendChunk("IDAT", Zlib.compress(filtered), to: &png)
        appendChunk("IEND", [], to: &png)
        return Data(png)
    }

    private static func bigEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }

    private static func appendChunk(_ type: String, _ data: [UInt8], to png: inout [UInt8]) {
        let typeBytes = Array(type.utf8)
        png += bigEndian(UInt32(data.count))
        png += typeBytes
        png += data
        png += bigEndian(Checksum.crc32(typeBytes + data))
    }
}

/// Bọc dữ liệu DEFLATE trong định dạng zlib (RFC 1950) để ghi vào chunk IDAT.
enum Zlib {
    static func compress(_ bytes: [UInt8]) -> [UInt8] {
        #if canImport(Darwin)
        // `.zlib` của Apple cho ra DEFLATE "trần" (RFC 1951), không có 2 byte đầu và Adler-32 cuối
        // của zlib, nên tự thêm hai phần đó.
        if let deflated = try? (Data(bytes) as NSData).compressed(using: .zlib) {
            return [0x78, 0x9C] + [UInt8](deflated as Data) + adlerBytes(bytes)
        }
        #endif
        return storedBlocks(bytes)
    }

    /// DEFLATE chỉ gồm các khối không nén (loại 0), mỗi khối tối đa 65 535 byte.
    static func storedBlocks(_ bytes: [UInt8]) -> [UInt8] {
        var output: [UInt8] = [0x78, 0x01]
        output.reserveCapacity(bytes.count + bytes.count / 65_535 * 5 + 11)
        var start = 0
        repeat {
            let end = min(start + 65_535, bytes.count)
            let length = end - start
            output.append(end == bytes.count ? 1 : 0)   // bit 1: khối cuối; bit 2–3: loại 0
            output += [UInt8(length & 0xFF), UInt8(length >> 8),
                       UInt8(~length & 0xFF), UInt8(~length >> 8 & 0xFF)]
            output += bytes[start..<end]
            start = end
        } while start < bytes.count
        return output + adlerBytes(bytes)
    }

    private static func adlerBytes(_ bytes: [UInt8]) -> [UInt8] {
        let adler = Checksum.adler32(bytes)
        return [UInt8(adler >> 24), UInt8(adler >> 16 & 0xFF), UInt8(adler >> 8 & 0xFF), UInt8(adler & 0xFF)]
    }
}
