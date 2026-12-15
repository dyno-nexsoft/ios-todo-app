/// Mức sai lệch cho phép khi so ảnh với ảnh mẫu.
///
/// Không so "giống hệt từng byte": cùng một view nhưng bản Xcode, bản iOS Simulator hay máy CI khác
/// nhau có thể vẽ viền chữ (anti-aliasing) lệch đôi chút. Hai ngưỡng:
/// - `maxColorDelta`: một pixel chỉ bị tính là "khác" khi có kênh màu lệch NHIỀU HƠN số này (0…255).
///   Lệch ít hơn là nhiễu khi vẽ, mắt không thấy.
/// - `maxDifferentPixelRatio`: ảnh chỉ bị coi là khác khi số pixel "khác" vượt tỉ lệ này (0…1).
///   Vài pixel ở viền chữ thì bỏ qua; một dòng chữ đổi nội dung thì vượt ngưỡng ngay.
public struct SnapshotTolerance: Equatable, Sendable {
    public var maxColorDelta: Int
    public var maxDifferentPixelRatio: Double

    public init(maxColorDelta: Int, maxDifferentPixelRatio: Double) {
        self.maxColorDelta = min(max(maxColorDelta, 0), 255)
        self.maxDifferentPixelRatio = min(max(maxDifferentPixelRatio, 0), 1)
    }

    /// Mặc định: lệch quá 8/255 (khoảng 3%) mới tính là khác, và tối đa 0,1% số pixel được khác.
    ///
    /// Đây là một sự đánh đổi, không có con số "đúng": ảnh 780×1 040 pixel được phép khác khoảng
    /// 800 pixel. Đủ cho viền chữ vẽ lệch rải rác, đổi màu hay đổi bố cục thì vượt ngay; nhưng đổi
    /// một ký tự nhỏ (khoảng 100–300 pixel ở scale 2) có thể lọt. Ngưỡng càng chặt càng bắt được thay
    /// đổi nhỏ, nhưng càng hay đỏ khi máy CI đổi bản Xcode. Xem docs/bai-22-snapshot-va-hieu-nang.md.
    public static let standard = SnapshotTolerance(maxColorDelta: 8, maxDifferentPixelRatio: 0.001)

    /// Giống hệt từng byte. Dùng trong unit test của bộ so sánh.
    public static let exact = SnapshotTolerance(maxColorDelta: 0, maxDifferentPixelRatio: 0)
}

/// Kết quả so hai ảnh cùng kích thước.
public struct ImageDifference: Equatable, Sendable {
    /// Hình chữ nhật nhỏ nhất chứa mọi pixel khác (toạ độ pixel, tính cả hai đầu).
    public struct Region: Equatable, Sendable {
        public var minColumn: Int
        public var minRow: Int
        public var maxColumn: Int
        public var maxRow: Int
    }

    public let width: Int
    public let height: Int
    /// Số pixel có ít nhất một kênh lệch quá `tolerance.maxColorDelta`.
    public let differentPixels: Int
    /// Độ lệch lớn nhất của một kênh trên cả ảnh (0…255), kể cả pixel lệch dưới ngưỡng.
    public let maxChannelDelta: Int
    /// `nil` khi không có pixel nào khác.
    public let region: Region?
    public let tolerance: SnapshotTolerance

    public var totalPixels: Int { width * height }
    public var differentRatio: Double { Double(differentPixels) / Double(totalPixels) }
    public var isWithinTolerance: Bool { differentRatio <= tolerance.maxDifferentPixelRatio }
}

public enum ImageDiff {
    /// So từng pixel của hai ảnh.
    /// - Returns: `nil` nếu hai ảnh khác kích thước (không so từng pixel được).
    public static func compare(
        reference: SnapshotImage,
        actual: SnapshotImage,
        tolerance: SnapshotTolerance = .standard
    ) -> ImageDifference? {
        guard reference.width == actual.width, reference.height == actual.height else { return nil }

        var differentPixels = 0
        var maxChannelDelta = 0
        var region: ImageDifference.Region?
        reference.rgba.withUnsafeBufferPointer { expected in
            actual.rgba.withUnsafeBufferPointer { got in
                for pixel in 0..<(reference.width * reference.height) {
                    let delta = channelDelta(expected, got, at: pixel * 4)
                    maxChannelDelta = max(maxChannelDelta, delta)
                    guard delta > tolerance.maxColorDelta else { continue }
                    differentPixels += 1
                    let column = pixel % reference.width
                    let row = pixel / reference.width
                    if var current = region {
                        current.minColumn = min(current.minColumn, column)
                        current.maxColumn = max(current.maxColumn, column)
                        current.maxRow = row   // duyệt từ trên xuống: hàng sau luôn lớn hơn
                        region = current
                    } else {
                        region = .init(minColumn: column, minRow: row, maxColumn: column, maxRow: row)
                    }
                }
            }
        }
        return ImageDifference(width: reference.width, height: reference.height,
                               differentPixels: differentPixels, maxChannelDelta: maxChannelDelta,
                               region: region, tolerance: tolerance)
    }

    /// Ảnh khác biệt để người xem biết khác ở đâu: ảnh mẫu được làm nhạt đi (xám), pixel khác tô đỏ.
    /// Hai ảnh phải cùng kích thước.
    public static func differenceImage(
        reference: SnapshotImage,
        actual: SnapshotImage,
        maxColorDelta: Int = SnapshotTolerance.standard.maxColorDelta
    ) throws -> SnapshotImage {
        precondition(reference.width == actual.width && reference.height == actual.height,
                     "Ảnh khác biệt cần hai ảnh cùng kích thước")
        var output = [UInt8](repeating: 255, count: reference.rgba.count)
        reference.rgba.withUnsafeBufferPointer { expected in
            actual.rgba.withUnsafeBufferPointer { got in
                for start in stride(from: 0, to: expected.count, by: 4) {
                    if channelDelta(expected, got, at: start) > maxColorDelta {
                        output[start] = 255   // đỏ
                        output[start + 1] = 0
                        output[start + 2] = 0
                    } else {
                        // Độ sáng của ảnh mẫu, kéo về gần trắng (còn 1/4 độ đậm) để vùng đỏ nổi lên
                        let luminance = (Int(expected[start]) * 299 + Int(expected[start + 1]) * 587
                            + Int(expected[start + 2]) * 114) / 1_000
                        let faded = UInt8(255 - (255 - luminance) / 4)
                        output[start] = faded
                        output[start + 1] = faded
                        output[start + 2] = faded
                    }
                }
            }
        }
        return try SnapshotImage(width: reference.width, height: reference.height, rgba: output)
    }

    /// Độ lệch lớn nhất giữa 4 kênh của pixel bắt đầu ở byte `start`.
    private static func channelDelta(
        _ first: UnsafeBufferPointer<UInt8>,
        _ second: UnsafeBufferPointer<UInt8>,
        at start: Int
    ) -> Int {
        var delta = 0
        for channel in start..<(start + 4) {
            delta = max(delta, abs(Int(first[channel]) - Int(second[channel])))
        }
        return delta
    }
}
