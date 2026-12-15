import CIShared
import XCTest

/// Bài 12: link `ciapp://connect?server=…` (nội dung mã QR) điền sẵn địa chỉ vào màn Kết nối.
///
/// Simulator không có camera nên không quét thật được. Mã QR chỉ là cách đưa đoạn chữ này vào app;
/// phần đọc mã trong ảnh được unit test kiểm tra riêng (CIAppTests/QRImageReaderTests.swift).
final class QRConnectTests: UITestCase {
    @MainActor
    func testConnectLinkFillsAddress() throws {
        let app = launchApp()
        let field = element(AccessibilityID.addressField, in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        // `XCUIApplication.open(_:)` đưa URL cho app y như khi người dùng chạm vào link
        app.open(DeepLink.connect(server: "demo.local").url)

        let filled = NSPredicate(format: "value == %@", "demo.local")
        expectation(for: filled, evaluatedWith: field)
        waitForExpectations(timeout: 10)

        // Chỉ điền, không tự kết nối: vẫn ở màn Kết nối, nút Kết nối bấm được
        XCTAssertTrue(element(AccessibilityID.connectButton, in: app).isEnabled)
        XCTAssertFalse(element(AccessibilityID.connectError, in: app).exists)

        // Simulator không có camera: chỉ có "Chọn ảnh có mã QR". iPhone thật có thêm "Quét mã QR".
        let scan = element(AccessibilityID.scanQRButton, in: app)
        let pickPhoto = element(AccessibilityID.pickQRPhotoButton, in: app)
        XCTAssertTrue(scan.exists || pickPhoto.exists, "Không thấy nút quét mã QR hay chọn ảnh có mã QR")

        snapshot("21-quet-qr")
    }
}
