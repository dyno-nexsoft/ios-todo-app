import CIFeatures
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Testing
@testable import CIApp

/// Tạo ảnh mã QR bằng Core Image rồi đọc lại bằng hàm Vision của app (Bài 12).
///
/// Chỉ chạy trên CI macOS (Core Image và Vision không có trên Windows): CIAppTests chỉ chạy trong
/// Xcode, không thuộc package CIKit.
struct QRImageReaderTests {
    /// Ảnh PNG chứa mã QR của `text`, giống ảnh chụp màn hình một mã QR.
    private func qrCodePNG(_ text: String) throws -> Data {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        // Ảnh gốc 1 điểm ảnh cho mỗi ô của mã: phóng to 10 lần cho giống ảnh thật
        let code = try #require(filter.outputImage)
            .transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        // Viền trắng rộng xung quanh ("quiet zone"), máy đọc mã cần khoảng trống này
        let background = CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -80, dy: -80))
        return try png(of: code.composited(over: background))
    }

    private func png(of image: CIImage) throws -> Data {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        return try #require(CIContext().pngRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace, options: [:]))
    }

    /// Nội dung đọc lại phải đúng như ban đầu, và đổi được thành địa chỉ máy chủ.
    @Test(arguments: [
        ("https://ten-may.local", "https://ten-may.local"),
        ("ten-may.local:8443", "ten-may.local:8443"),
        ("ciapp://connect?server=demo.local", "demo.local"),
    ])
    func readsBackGeneratedCode(text: String, expectedAddress: String) throws {
        let payloads = try QRImageReader.detectQRCodes(inImageData: qrCodePNG(text))
        #expect(payloads == [text])
        #expect(try ServerQRCode.serverAddress(fromAnyOf: payloads) == expectedAddress)
    }

    /// Bản async mà màn Kết nối gọi (chạy Vision ngoài main thread) cho cùng kết quả.
    @Test func readsOffMainThread() async throws {
        let data = try qrCodePNG("demo.local")
        #expect(try await QRImageReader.readQRCodes(in: data) == ["demo.local"])
    }

    /// Ảnh không có mã QR: mảng rỗng, màn Kết nối báo "Không tìm thấy mã QR trong ảnh."
    @Test func imageWithoutCodeHasNoPayload() throws {
        let blank = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 300, height: 300))
        #expect(try QRImageReader.detectQRCodes(inImageData: png(of: blank)).isEmpty)
    }

    /// Dữ liệu không phải ảnh.
    @Test func rejectsDataThatIsNotAnImage() {
        #expect(throws: QRImageReader.ReadError.self) {
            try QRImageReader.detectQRCodes(inImageData: Data("không phải ảnh".utf8))
        }
    }
}
