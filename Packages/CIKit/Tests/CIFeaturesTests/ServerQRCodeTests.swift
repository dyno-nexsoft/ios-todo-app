import Foundation
import Testing
@testable import CIFeatures
@testable import CINetworking
@testable import CIShared

// Bài 12: đọc nội dung mã QR thành địa chỉ máy chủ, và deep link `ciapp://connect?server=…`.
// Logic thuần nên chạy được cả bằng `swift test` trên Windows. Phần đọc mã QR trong ẢNH (Vision)
// nằm ở QRImageReaderTests, chỉ chạy trên CI macOS.

struct ServerQRCodeTests {
    /// Nội dung QR hợp lệ → địa chỉ điền vào ô (giữ nguyên như người dùng gõ, bỏ khoảng trắng hai đầu).
    @Test(arguments: [
        ("https://ten-may.local", "https://ten-may.local"),
        ("ten-may.local:8443", "ten-may.local:8443"),
        ("  ci.local\n", "ci.local"),
        ("http://192.168.1.10:8080/api/v1", "http://192.168.1.10:8080/api/v1"),
        ("HTTPS://CI.local", "HTTPS://CI.local"),
        ("ciapp://connect?server=demo.local", "demo.local"),
        ("CIAPP://Connect?server=demo.local", "demo.local"),
        ("ciapp://connect?server=https%3A%2F%2Fci.local%3A8443", "https://ci.local:8443"),
        ("ciapp://connect?server=https://ci.local:8443/api/v1", "https://ci.local:8443/api/v1"),
    ])
    func acceptsServerAddress(payload: String, expected: String) throws {
        let address = try ServerQRCode.serverAddress(from: payload)
        #expect(address == expected)
        // Bấm Kết nối thì `ServerAddress.normalize` phải hiểu được địa chỉ này
        #expect(ServerAddress.normalize(address) != nil)
    }

    @Test(arguments: ["", "   ", "\n"])
    func rejectsEmpty(payload: String) {
        #expect(throws: ServerQRCode.ParseError.empty) {
            try ServerQRCode.serverAddress(from: payload)
        }
    }

    /// Link của app nhưng không phải link kết nối, hoặc thiếu địa chỉ.
    @Test(arguments: [
        "ciapp://job/j-demo-107",
        "ciapp://settings",
        "ciapp://connect",
        "ciapp://connect?server=",
        "ciapp://connect?host=ci.local",
    ])
    func rejectsAppLinkWithoutServer(payload: String) {
        #expect(throws: ServerQRCode.ParseError.linkWithoutServer) {
            try ServerQRCode.serverAddress(from: payload)
        }
    }

    /// Các loại mã QR hay gặp khác: không phải địa chỉ máy chủ.
    @Test(arguments: [
        "Xin chào",                                   // chữ thường, có khoảng trắng
        "mailto:ban@example.com",                     // email
        "WIFI:S:TenMang;T:WPA;P:matkhau;;",           // Wi-Fi
        "otpauth://totp/CI?secret=ABC",               // mã xác thực 2 bước
        "ftp://ci.local",                             // giao thức khác
        "tel:0123456789",                             // số điện thoại
        "https://user:pass@ci.local",                 // địa chỉ kèm mật khẩu
        "ciapp://connect?server=otpauth://totp/CI",   // link kết nối chứa địa chỉ sai
        "ciapp://connect?server=a%20b",               // địa chỉ có khoảng trắng
    ])
    func rejectsOtherContent(payload: String) {
        #expect(throws: ServerQRCode.ParseError.notServerAddress) {
            try ServerQRCode.serverAddress(from: payload)
        }
    }

    /// Ảnh có nhiều mã QR: lấy mã đầu tiên là địa chỉ hợp lệ.
    @Test func picksFirstValidAddressAmongCodes() throws {
        let address = try ServerQRCode.serverAddress(fromAnyOf: ["WIFI:S:TenMang;;", "ci.local", "other.local"])
        #expect(address == "ci.local")
    }

    @Test func reportsMissingOrInvalidCodes() {
        #expect(throws: ServerQRCode.ParseError.noQRCode) {
            try ServerQRCode.serverAddress(fromAnyOf: [])
        }
        // Không mã nào hợp lệ: báo lỗi của mã đầu tiên
        #expect(throws: ServerQRCode.ParseError.notServerAddress) {
            try ServerQRCode.serverAddress(fromAnyOf: ["Xin chào", "ciapp://job/1"])
        }
    }

    /// Mọi lỗi đều có câu giải thích cho người dùng.
    @Test(arguments: [
        ServerQRCode.ParseError.noQRCode, .empty, .linkWithoutServer, .notServerAddress,
    ])
    func everyErrorHasMessage(error: ServerQRCode.ParseError) {
        #expect(!(error.errorDescription ?? "").isEmpty)
    }
}

struct ConnectLinkTests {
    @Test func parsesConnectLink() throws {
        let url = try #require(URL(string: "ciapp://connect?server=demo.local"))
        #expect(DeepLink(url: url) == .connect(server: "demo.local"))
    }

    @Test func buildsExpectedURL() {
        #expect(DeepLink.connect(server: "demo.local").url.absoluteString == "ciapp://connect?server=demo.local")
    }

    /// Dựng URL rồi phân tích lại phải ra đúng địa chỉ ban đầu, kể cả ký tự đặc biệt của query.
    @Test(arguments: [
        "demo.local",
        "https://ten-may.local:8443/api/v1",
        "192.168.1.10:8080",
        "a&b=c+d#e",
    ])
    func roundTrips(server: String) {
        let link = DeepLink.connect(server: server)
        #expect(DeepLink(url: link.url) == link)
    }

    @Test(arguments: [
        "ciapp://connect",                     // thiếu server
        "ciapp://connect?server=",             // server rỗng
        "ciapp://connect?server=%20",          // chỉ có khoảng trắng
        "ciapp://connect/extra?server=a.local",   // thừa phần đường dẫn
    ])
    func rejectsInvalidConnectLinks(text: String) throws {
        let url = try #require(URL(string: text))
        #expect(DeepLink(url: url) == nil)
    }
}

@MainActor
struct ConnectLinkRouterTests {
    /// Chưa kết nối: màn Kết nối đang hiện, chỉ cần giữ địa chỉ cho nó điền vào.
    @Test func keepsAddressWhenDisconnected() {
        let router = AppRouter(selectedTab: .jobs)
        router.open(.connect(server: "demo.local"), isConnected: false)
        #expect(router.pendingServerAddress == "demo.local")
        #expect(router.selectedTab == .jobs)
    }

    /// Đang kết nối: mở Cài đặt (có nút Ngắt kết nối), địa chỉ chờ sẵn cho màn Kết nối.
    @Test func opensSettingsWhenConnected() {
        let router = AppRouter(selectedTab: .build)
        router.open(.connect(server: "demo.local"), isConnected: true)
        #expect(router.pendingServerAddress == "demo.local")
        #expect(router.selectedTab == .settings)
    }

    /// Link khác không đụng tới địa chỉ đang chờ.
    @Test func otherLinksKeepPendingAddress() {
        let router = AppRouter()
        router.open(.connect(server: "demo.local"), isConnected: false)
        router.open(.tab(.build))
        #expect(router.pendingServerAddress == "demo.local")
    }
}
