import CIShared
import StoreKitTest
import XCTest

/// Mục "Ủng hộ tác giả" trong Cài đặt, với cửa hàng giả của StoreKit (`Config/Products.storekit`).
///
/// Test chỉ kiểm tới bước HIỂN THỊ gói, không bấm mua: hộp thoại xác nhận mua thuộc hệ thống, và
/// trên Simulator iOS 26 đã có báo cáo `disableDialogs` không tắt được nó (test sẽ treo).
/// Luồng mua được kiểm bằng unit test (CIAppTests/TipStoreKitTests.swift).
final class TipSectionTests: UITestCase {
    @MainActor
    func testTipSectionShowsProductsWithPrices() throws {
        // Tạo phiên cửa hàng giả TRƯỚC khi mở app, để app dùng nó ngay từ lúc khởi động
        let bundle = Bundle(for: Self.self)
        let url = try XCTUnwrap(bundle.url(forResource: "Products", withExtension: "storekit"),
                                "Không thấy Products.storekit trong bundle UI test: xem sources của CIAppUITests trong project.yml")
        let session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()

        // Phiên bị giải phóng thì app mất cửa hàng giả: giữ nó sống tới hết test
        withExtendedLifetime(session) {
            let app = launchApp([LaunchArgument.demo, LaunchArgument.tab, AppTab.settings.rawValue])
            XCTAssertTrue(element(AccessibilityID.disconnectButton, in: app).waitForExistence(timeout: 10))
            checkTipSection(in: app)
        }
    }

    @MainActor
    private func checkTipSection(in app: XCUIApplication) {
        // Mục Ủng hộ nằm gần cuối Form: cuộn xuống. Form chỉ tạo các dòng sắp hiện lên màn hình.
        let firstTip = element(AccessibilityID.tip(TipProduct.small), in: app)
        for _ in 0..<4 where !firstTip.exists {
            app.swipeUp()
        }

        // StoreKit tải gói bất đồng bộ: chờ dòng đầu tiên hiện ra
        guard firstTip.waitForExistence(timeout: 20) else {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "cay-phan-tu"
            tree.lifetime = .keepAlways
            add(tree)
            let reason = element(AccessibilityID.tipsUnavailable, in: app).exists
                ? "App báo \"Chưa tải được sản phẩm\": cửa hàng giả chưa tới được app"
                : "Không thấy mục Ủng hộ tác giả"
            XCTFail(reason)
            return
        }
        // Gói đã hiện thì kéo tiêu đề mục lên gần đầu màn hình, cho cả mục nằm trọn trên màn hình (cho ảnh chụp).
        // Không vuốt cả trang (`swipeUp`): khoảng cuộn không cố định, Form chỉ giữ các dòng đang hiện, vuốt quá tay
        // thì dòng gói đầu tiên ra khỏi màn hình và biến mất khỏi cây phần tử (gặp từ khi mục Giao diện ngắn đi:
        // Chế độ màu thành một dòng). Kéo từ tiêu đề mục chứ không từ dòng gói, để không chạm nhầm nút mua.
        let header = app.staticTexts["Ủng hộ tác giả"].firstMatch
        if header.exists {
            header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        }

        for productID in TipProduct.allIDs {
            let row = element(AccessibilityID.tip(productID), in: app)
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Thiếu gói \(productID)")
            // Nhãn của dòng gồm tên, mô tả và giá. Giá đến từ StoreKit nên chỉ kiểm có chữ số.
            XCTAssertTrue(row.label.contains(where: \.isNumber), "Gói \(productID) chưa có giá: \(row.label)")
            XCTAssertTrue(row.isEnabled)
        }
        snapshot("22-ung-ho")
    }
}
