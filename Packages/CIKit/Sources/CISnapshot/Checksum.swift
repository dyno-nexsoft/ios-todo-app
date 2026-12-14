// Hai mã kiểm tra mà file PNG dùng để phát hiện file hỏng:
// - CRC-32 cuối mỗi chunk PNG (đặc tả PNG, mục 5.5);
// - Adler-32 cuối luồng zlib chứa dữ liệu ảnh (RFC 1950).
// Cả hai chỉ cần phép cộng, dịch bit và XOR, nên tự viết được bằng Swift thuần.

enum Checksum {
    /// Bảng tra 256 giá trị của CRC-32 (đa thức 0xEDB88320, giống zlib, PNG, ZIP). Tính một lần.
    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
        }
        return value
    }

    /// CRC-32 của các byte. Truyền `initial` là kết quả lần trước để tính tiếp nhiều đoạn.
    static func crc32(_ bytes: some Sequence<UInt8>, initial: UInt32 = 0) -> UInt32 {
        var crc = ~initial
        for byte in bytes {
            crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return ~crc
    }

    /// Adler-32: hai tổng chạy, chia lấy dư cho 65 521 (số nguyên tố lớn nhất nhỏ hơn 2^16).
    static func adler32(_ bytes: [UInt8]) -> UInt32 {
        let modulus: UInt32 = 65_521
        var sumA: UInt32 = 1
        var sumB: UInt32 = 0
        // Cộng tối đa 5 552 byte rồi mới chia lấy dư: không tràn UInt32, nhanh hơn chia mỗi byte.
        var start = 0
        while start < bytes.count {
            let end = min(start + 5_552, bytes.count)
            for index in start..<end {
                sumA += UInt32(bytes[index])
                sumB += sumA
            }
            sumA %= modulus
            sumB %= modulus
            start = end
        }
        return (sumB << 16) | sumA
    }
}
