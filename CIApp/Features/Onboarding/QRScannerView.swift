import SwiftUI
import Vision
import VisionKit

/// Camera quét mã QR, dùng `DataScannerViewController` của VisionKit (iOS 16+).
///
/// `DataScannerViewController` là UIKit (một `UIViewController`), SwiftUI không có sẵn bản tương
/// đương. `UIViewControllerRepresentable` bọc nó thành một View SwiftUI:
/// - `makeUIViewController`: tạo controller MỘT lần;
/// - `updateUIViewController`: SwiftUI gọi mỗi khi View được vẽ lại;
/// - `Coordinator`: object nhận delegate của controller (struct View không làm delegate được).
///
/// Swift 6: `DataScannerViewController` và `DataScannerViewControllerDelegate` đều khai báo
/// `@MainActor` trong VisionKit, nên Coordinator cũng gắn `@MainActor`: VisionKit gọi delegate
/// trên main thread. Khác với delegate thông báo (xem JobNotifier.swift), iOS gọi delegate đó
/// ngoài main thread nên KHÔNG được gắn `@MainActor`. Luôn xem khai báo trong SDK trước khi gắn.
struct QRScannerView: UIViewControllerRepresentable {
    /// Máy có quét được không: cần chip A12 trở lên (`isSupported`), có camera, người dùng không
    /// chặn quyền camera và không bị giới hạn bởi Thời gian sử dụng (`isAvailable`).
    /// Simulator không có camera nên luôn là `false`.
    @MainActor static var isAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    /// Nội dung mã QR đầu tiên quét được. Chỉ gọi một lần.
    let onScan: (String) -> Void
    /// Không bật được camera.
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan, onFailure: onFailure)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,   // hiện gợi ý "Đưa lại gần hơn"…
            isHighlightingEnabled: true
        )   // khung quanh mã QR đang thấy
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        context.coordinator.onFailure = onFailure
        // Bắt đầu quét khi controller đã được đưa lên màn hình (không bắt đầu trong make…)
        context.coordinator.startIfNeeded(scanner)
    }

    /// SwiftUI gỡ View (đóng sheet): tắt camera.
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: DataScannerViewControllerDelegate {
        var onScan: (String) -> Void
        var onFailure: () -> Void
        private var isStarted = false
        private var didScan = false

        init(onScan: @escaping (String) -> Void, onFailure: @escaping () -> Void) {
            self.onScan = onScan
            self.onFailure = onFailure
        }

        func startIfNeeded(_ scanner: DataScannerViewController) {
            guard !isStarted else { return }
            isStarted = true
            do {
                try scanner.startScanning()
            } catch {
                // Đang trong `updateUIViewController`: đổi @State của View cha ngay lúc này là
                // "sửa state trong lúc cập nhật View". Báo ở lượt chạy sau của main thread.
                Task { [weak self] in self?.onFailure() }
            }
        }

        /// VisionKit vừa nhận ra mã mới trong khung hình.
        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            guard !didScan else { return }
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    didScan = true
                    onScan(payload)
                    return
                }
            }
        }
    }
}
