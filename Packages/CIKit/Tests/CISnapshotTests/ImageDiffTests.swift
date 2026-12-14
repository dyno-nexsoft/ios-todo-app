import Testing
@testable import CISnapshot

// So hai ảnh và ngưỡng sai lệch (Bài 22), bằng ảnh nhỏ tự tạo.

private let gray = SnapshotImage.Pixel(red: 128, green: 128, blue: 128)

struct ImageDiffTests {
    @Test func identicalImagesHaveNoDifference() throws {
        let image = try SnapshotImage(width: 10, height: 10, fill: gray)
        let difference = try #require(ImageDiff.compare(reference: image, actual: image, tolerance: .exact))
        #expect(difference.differentPixels == 0)
        #expect(difference.maxChannelDelta == 0)
        #expect(difference.region == nil)
        #expect(difference.isWithinTolerance)
    }

    /// Lệch đúng bằng `maxColorDelta` vẫn là "giống" (nhiễu khi vẽ); lệch hơn 1 thì tính là khác.
    @Test func smallColorNoiseIsIgnored() throws {
        let reference = try SnapshotImage(width: 4, height: 1, fill: gray)
        var actual = reference
        actual[0, 0] = .init(red: 136, green: 128, blue: 128)   // lệch 8: bằng ngưỡng
        actual[1, 0] = .init(red: 128, green: 119, blue: 128)   // lệch 9: quá ngưỡng
        let tolerance = SnapshotTolerance(maxColorDelta: 8, maxDifferentPixelRatio: 0)
        let difference = try #require(ImageDiff.compare(reference: reference, actual: actual, tolerance: tolerance))
        #expect(difference.differentPixels == 1)
        #expect(difference.maxChannelDelta == 9)
        #expect(difference.region == .init(minColumn: 1, minRow: 0, maxColumn: 1, maxRow: 0))
    }

    /// Kênh alpha cũng được so: cùng màu nhưng trong suốt hơn là khác.
    @Test func alphaChannelCounts() throws {
        let reference = try SnapshotImage(width: 1, height: 1, fill: gray)
        let actual = try SnapshotImage(width: 1, height: 1, fill: .init(red: 128, green: 128, blue: 128, alpha: 0))
        let difference = try #require(ImageDiff.compare(reference: reference, actual: actual, tolerance: .standard))
        #expect(difference.differentPixels == 1)
        #expect(!difference.isWithinTolerance)
    }

    /// Ảnh 100 pixel, ngưỡng 2%: 2 pixel khác vẫn đạt, 3 pixel khác thì không.
    @Test(arguments: [(2, true), (3, false)])
    func ratioThreshold(changedPixels: Int, passes: Bool) throws {
        let reference = try SnapshotImage(width: 10, height: 10, fill: .white)
        var actual = reference
        for index in 0..<changedPixels {
            actual[index, 0] = .black
        }
        let tolerance = SnapshotTolerance(maxColorDelta: 8, maxDifferentPixelRatio: 0.02)
        let difference = try #require(ImageDiff.compare(reference: reference, actual: actual, tolerance: tolerance))
        #expect(difference.differentPixels == changedPixels)
        #expect(difference.isWithinTolerance == passes)
    }

    /// Vùng khác bao trọn mọi pixel khác, kể cả khi chúng nằm rải rác.
    @Test func regionCoversEveryDifferentPixel() throws {
        let reference = try SnapshotImage(width: 20, height: 10, fill: .white)
        var actual = reference
        actual[15, 2] = .black
        actual[3, 5] = .black
        actual[9, 8] = .black
        let difference = try #require(ImageDiff.compare(reference: reference, actual: actual))
        #expect(difference.region == .init(minColumn: 3, minRow: 2, maxColumn: 15, maxRow: 8))
    }

    @Test func differentSizesCannotBeCompared() throws {
        let reference = try SnapshotImage(width: 10, height: 10, fill: .white)
        let actual = try SnapshotImage(width: 10, height: 11, fill: .white)
        #expect(ImageDiff.compare(reference: reference, actual: actual) == nil)
    }

    /// Ảnh khác biệt: pixel khác màu đỏ, phần giống là ảnh mẫu đã làm nhạt (đen → xám nhạt 192).
    @Test func differenceImageMarksChangedPixelsInRed() throws {
        let reference = try SnapshotImage(width: 2, height: 1, fill: .black)
        var actual = reference
        actual[1, 0] = .white
        let picture = try ImageDiff.differenceImage(reference: reference, actual: actual)
        #expect(picture[0, 0] == .init(red: 192, green: 192, blue: 192))
        #expect(picture[1, 0] == .init(red: 255, green: 0, blue: 0))
    }

    @Test func toleranceIsClampedToValidRange() {
        let tolerance = SnapshotTolerance(maxColorDelta: 999, maxDifferentPixelRatio: -1)
        #expect(tolerance.maxColorDelta == 255)
        #expect(tolerance.maxDifferentPixelRatio == 0)
    }
}
