import CISnapshot
import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

/// Giao diện sáng hoặc tối: mỗi snapshot được vẽ cả hai, thành hai ảnh mẫu `<tên>-sang`, `<tên>-toi`.
enum SnapshotAppearance: String, CaseIterable, Sendable, CustomTestStringConvertible {
    case light = "sang"
    case dark = "toi"

    var colorScheme: ColorScheme {
        switch self {
        case .light: .light
        case .dark: .dark
        }
    }

    var testDescription: String { rawValue }
}

/// Snapshot test (Bài 22): vẽ view thành ảnh với điều kiện cố định, rồi so với ảnh mẫu trong
/// `CIAppTests/__Snapshots__/` bằng module CISnapshot (thuần Swift, có unit test chạy cả trên Windows).
///
/// Khác ảnh chụp màn hình của UI test (`snapshot()` trong UITestCase): ảnh chụp màn hình chỉ để NGƯỜI xem,
/// còn ở đây MÁY so từng pixel, và test đỏ khi giao diện đổi ngoài ý muốn.
///
/// Mọi thứ có thể làm ảnh khác nhau giữa hai lần chạy đều được cố định:
/// - kích thước khung (`size`) và `scale` 2: ảnh luôn đúng số pixel đó;
/// - sáng/tối (`colorScheme`), cỡ chữ (`dynamicTypeSize` .large, mặc định của iOS);
/// - ngôn ngữ vi_VN, múi giờ và lịch UTC (cho các view đọc từ `environment`);
/// - dữ liệu: ngày giờ cố định, không mạng, không animation.
/// Chữ hiện bằng `formatted()` (không qua `environment`) và tên dịch trong String Catalog thì theo
/// ngôn ngữ của Simulator CI: ảnh mẫu phải được tạo trên chính CI (xem docs/bai-22-snapshot-va-hieu-nang.md).
@MainActor
enum ViewSnapshot {
    /// Thư mục ảnh mẫu, cạnh file này trong repo. Simulator chạy trên chính máy Mac nên đọc/ghi được
    /// thẳng vào thư mục của repo (đường dẫn `#filePath` lúc biên dịch).
    static let referenceDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("__Snapshots__", isDirectory: true)

    /// Mỗi điểm thành 2×2 pixel. Cố định (không lấy theo màn hình máy) để ảnh luôn cùng kích thước.
    static let scale: CGFloat = 2

    /// Vẽ `view` ở chế độ sáng và tối rồi so với ảnh mẫu `<name>-sang.png` / `<name>-toi.png`.
    ///
    /// Khác quá ngưỡng thì test đỏ, đính kèm ảnh thực tế, ảnh mẫu và ảnh khác biệt (xem trong báo cáo test
    /// của Xcode, hoặc thư mục `snapshots-failed` trong artifact của CI). Chưa có ảnh mẫu thì ghi ảnh
    /// mới và KHÔNG đỏ.
    static func verify(
        _ view: some View,
        named name: String,
        appearance: SnapshotAppearance,
        size: CGSize,
        tolerance: SnapshotTolerance = .standard,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let image = try render(view, size: size, colorScheme: appearance.colorScheme)
        let configuration = SnapshotConfiguration.fromEnvironment(referenceDirectory: referenceDirectory, tolerance: tolerance)
        let result = try SnapshotVerifier(configuration: configuration)
            .verify(image, named: "\(name)-\(appearance.rawValue)")

        for file in result.attachments {
            // [UInt8] thay vì Data: Data chỉ là Attachable khi có lớp nối Testing + Foundation
            Attachment.record([UInt8](file.png), named: file.name, sourceLocation: sourceLocation)
        }
        if result.isFailure {
            Issue.record(Comment(rawValue: result.message), sourceLocation: sourceLocation)
        } else {
            print("📸 \(result.message)")
        }
    }

    /// Vẽ view thành ảnh RGBA với các điều kiện cố định ở trên.
    static func render(_ view: some View, size: CGSize, colorScheme: ColorScheme) throws -> SnapshotImage {
        let utc = try #require(TimeZone(identifier: "UTC"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc

        let content = view
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            // Nền kín cả khung: ảnh không có pixel trong suốt (khi so sánh, alpha cũng là một kênh)
            .background(Color(uiColor: .systemGroupedBackground))
            .environment(\.colorScheme, colorScheme)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.locale, Locale(identifier: "vi_VN"))
            .environment(\.timeZone, utc)
            .environment(\.calendar, calendar)

        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        let cgImage = try #require(renderer.cgImage, "ImageRenderer không vẽ được view")
        return try rgbaImage(from: cgImage)
    }

    /// Đọc điểm ảnh của `CGImage` thành RGBA 8 bit trong không gian màu sRGB.
    ///
    /// Vẽ lại vào một `CGContext` do mình tạo, thay vì đọc thẳng dữ liệu của `CGImage`: ảnh của
    /// ImageRenderer có thể dùng không gian màu rộng (Display P3), 16 bit hay thứ tự kênh khác, tuỳ
    /// bản iOS. Vẽ lại thì luôn được đúng một dạng, giống dạng của ảnh mẫu.
    static func rgbaImage(from cgImage: CGImage) throws -> SnapshotImage {
        let width = cgImage.width
        let height = cgImage.height
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            else { return false }
            // Hàng đầu tiên trong bộ nhớ là hàng trên cùng của ảnh, đúng thứ tự SnapshotImage cần
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn, "Không tạo được CGContext \(width)×\(height)")
        return try SnapshotImage(width: width, height: height, rgba: bytes)
    }
}
