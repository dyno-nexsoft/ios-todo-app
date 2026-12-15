import CIShared
import XCTest

/// Các luồng chính của app, chạy trên máy chủ giả lập (GitHub Actions không vào được LAN của bạn).
final class CIAppUITests: UITestCase {
    /// Màn Kết nối: địa chỉ sai thì báo lỗi, bấm "Dùng thử" thì vào app.
    @MainActor
    func testConnectScreenValidatesAndOpensDemo() throws {
        let app = launchApp()
        let field = element(AccessibilityID.addressField, in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10))

        type("a b", into: field, in: app)
        element(AccessibilityID.connectButton, in: app).tap()
        XCTAssertTrue(app.staticTexts["Địa chỉ máy chủ không hợp lệ."].waitForExistence(timeout: 5))

        element(AccessibilityID.demoButton, in: app).tap()
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).waitForExistence(timeout: 10))
    }

    /// Job lỗi: thấy nguyên nhân, mở log thấy đúng dòng báo lỗi.
    @MainActor
    func testFailedJobShowsReasonAndLog() throws {
        let app = launchDemo()
        openJob("j-demo-107", in: app)
        XCTAssertEqual(element(AccessibilityID.jobState, in: app).label, "Lỗi")
        XCTAssertTrue(element(containing: "2 tests failed", in: app).exists)

        element(AccessibilityID.openLogButton, in: app).tap()
        XCTAssertTrue(element(containing: "testMergeKeepsNewest", in: app).waitForExistence(timeout: 10))
    }

    /// Bộ lọc: chọn "Lỗi" thì chỉ còn job lỗi.
    @MainActor
    func testFilterShowsOnlyFailedJobs() throws {
        let app = launchDemo()
        element(AccessibilityID.filterMenu, in: app).tap()
        app.buttons["Lỗi"].firstMatch.tap()

        XCTAssertTrue(element(AccessibilityID.job("j-demo-102"), in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element(AccessibilityID.job("j-demo-107"), in: app).exists)
        XCTAssertFalse(element(AccessibilityID.job("j-demo-108"), in: app).exists)
    }

    /// Huỷ job đang chạy: có hộp thoại xác nhận, xong thì trạng thái thành "Đã huỷ".
    @MainActor
    func testCancelRunningJob() throws {
        let app = launchDemo()
        openJob("j-demo-108", in: app)
        XCTAssertEqual(element(AccessibilityID.jobState, in: app).label, "Đang chạy")

        element(AccessibilityID.jobActionsMenu, in: app).tap()
        app.buttons["Huỷ job"].firstMatch.tap()
        let confirm = element(AccessibilityID.confirmCancelButton, in: app)   // nút trong hộp thoại xác nhận
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        let state = element(AccessibilityID.jobState, in: app)
        let cancelled = NSPredicate(format: "label == %@", "Đã huỷ")
        expectation(for: cancelled, evaluatedWith: state)
        waitForExpectations(timeout: 5)
    }

    /// Tab Build: form dựng từ OpenAPI, bấm Build thì sang chi tiết job mới.
    @MainActor
    func testStartBuildOpensNewJob() throws {
        let app = launchDemo()
        openTab("Build", in: app)
        XCTAssertTrue(element(AccessibilityID.field("branch"), in: app).waitForExistence(timeout: 10))

        element(AccessibilityID.startBuildButton, in: app).tap()

        let state = element(AccessibilityID.jobState, in: app)
        XCTAssertTrue(state.waitForExistence(timeout: 10))
        XCTAssertTrue(["Đang chờ", "Đang chạy"].contains(state.label), "Trạng thái: \(state.label)")
    }

    /// Tab Build: bàn phím số của ô build_number không có phím Return, nút "Xong" phía trên bàn phím phải đóng được nó.
    @MainActor
    func testKeyboardDoneButtonClosesNumberPad() throws {
        let app = launchDemo()
        openTab("Build", in: app)
        let field = element(AccessibilityID.field("build_number"), in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        dismissKeyboardTipIfNeeded(in: app)

        let done = element(AccessibilityID.keyboardDoneButton, in: app)
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Không có nút Xong phía trên bàn phím")
        done.tap()

        let closed = NSPredicate(format: "exists == false")
        expectation(for: closed, evaluatedWith: done)
        waitForExpectations(timeout: 5)
    }

    /// Cài đặt: lưu API key vào Keychain, rồi xoá.
    @MainActor
    func testSaveAndDeleteAPIKey() throws {
        let app = launchDemo()
        openTab("Cài đặt", in: app)

        let field = app.secureTextFields[AccessibilityID.apiKeyField]
        type("demo-secret", into: field, in: app)
        element(AccessibilityID.saveAPIKeyButton, in: app).tap()
        let deleteButton = element(AccessibilityID.deleteAPIKeyButton, in: app)   // chỉ hiện khi đã có key
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))

        deleteButton.tap()
        XCTAssertTrue(app.secureTextFields[AccessibilityID.apiKeyField].waitForExistence(timeout: 5))
    }

    /// Ngắt kết nối thì quay về màn Kết nối.
    @MainActor
    func testDisconnectReturnsToConnectScreen() throws {
        let app = launchDemo()
        openTab("Cài đặt", in: app)
        element(AccessibilityID.disconnectButton, in: app).tap()

        let confirm = element(AccessibilityID.confirmDisconnectButton, in: app)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(element(AccessibilityID.addressField, in: app).waitForExistence(timeout: 5))
    }
}
