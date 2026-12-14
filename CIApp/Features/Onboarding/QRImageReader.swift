import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Tìm mã QR trong một ảnh (ảnh chụp màn hình, ảnh trong Thư viện) bằng framework Vision.
///
/// Vision chạy ĐỒNG BỘ và tốn vài trăm mili giây: gọi trên main thread thì giao diện bị đứng.
/// View gọi `readQRCodes(in:)`, hàm này đẩy việc sang luồng nền bằng `Task.detached`.
///
/// Swift 6: `VNImageRequestHandler`, `VNDetectBarcodesRequest` và `CGImage` không `Sendable`, nên
/// chúng được tạo, dùng và bỏ đi trong CÙNG một hàm đồng bộ. Chỉ dữ liệu ảnh (`Data`) đi vào và
/// danh sách chuỗi (`[String]`) đi ra là qua lại giữa các luồng, cả hai đều `Sendable`.
enum QRImageReader {
    enum ReadError: LocalizedError {
        /// Dữ liệu không phải ảnh, hoặc định dạng ảnh không đọc được.
        case unreadableImage
        /// Mọi phiên bản thuật toán của Vision đều báo lỗi.
        case visionFailed(any Error)

        var errorDescription: String? {
            switch self {
            case .unreadableImage:
                String(localized: "Không đọc được ảnh này.")
            case .visionFailed(let error):
                String(localized: "Không tìm được mã QR trong ảnh: \(error.localizedDescription)")
            }
        }
    }

    /// Nội dung các mã QR trong ảnh, chạy ngoài main thread. Không có mã nào thì trả về mảng rỗng.
    static func readQRCodes(in imageData: Data) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            try Self.detectQRCodes(inImageData: imageData)
        }.value
    }

    /// Bản đồng bộ của `readQRCodes(in:)`. ĐỪNG gọi trên main thread.
    /// Đọc được PNG, JPEG, HEIC… (mọi định dạng ImageIO hỗ trợ).
    static func detectQRCodes(inImageData imageData: Data) throws -> [String] {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw ReadError.unreadableImage }
        return try detectQRCodes(in: image)
    }

    /// Thử lần lượt từ phiên bản thuật toán (revision) MỚI NHẤT về cũ nhất.
    ///
    /// Trên iOS Simulator, các revision mới của `VNDetectBarcodesRequest` có thể báo lỗi
    /// "Could not create inference context" hoặc chạy được mà không thấy mã nào (Simulator không
    /// có Neural Engine). Revision cũ hơn vẫn đọc được. Trên iPhone thật, revision mới nhất đọc
    /// được ngay ở lần thử đầu.
    static func detectQRCodes(in image: CGImage) throws -> [String] {
        var lastError: (any Error)?
        var anyRevisionRan = false
        for revision in VNDetectBarcodesRequest.supportedRevisions.reversed() {
            let request = VNDetectBarcodesRequest()
            request.revision = revision
            request.symbologies = [.qr]
            // Handler mới cho mỗi lần thử: handler đã `perform` lỗi một lần có thể lỗi tiếp.
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
            } catch {
                lastError = error
                continue
            }
            anyRevisionRan = true
            let payloads = (request.results ?? []).compactMap(\.payloadStringValue)
            if !payloads.isEmpty { return payloads }
        }
        if anyRevisionRan { return [] }
        throw ReadError.visionFailed(lastError ?? ReadError.unreadableImage)
    }
}
