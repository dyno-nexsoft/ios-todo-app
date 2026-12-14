import Foundation
import Testing
@testable import CIShared

// Bài 9: deep link, điều hướng từ ngoài vào, theo dõi job để gửi thông báo.
// Toàn logic thuần nên chạy được cả bằng `swift test` trên Windows.

struct DeepLinkTests {
    @Test func parsesJobLink() throws {
        let url = try #require(URL(string: "ciapp://job/j-demo-107"))
        #expect(DeepLink(url: url) == .job(id: "j-demo-107"))
    }

    /// Scheme và host không phân biệt chữ hoa (iOS cũng vậy), id thì giữ nguyên.
    @Test func ignoresCaseOfSchemeAndHost() throws {
        let url = try #require(URL(string: "CIApp://JOB/J-Demo-107"))
        #expect(DeepLink(url: url) == .job(id: "J-Demo-107"))
    }

    @Test(arguments: AppTab.allCases)
    func parsesEveryTab(tab: AppTab) throws {
        let url = try #require(URL(string: "ciapp://\(tab.rawValue)"))
        #expect(DeepLink(url: url) == .tab(tab))
    }

    /// Link lạ hoặc sai dạng: bỏ qua, không mở màn hình sai.
    @Test(arguments: [
        "https://job/j-demo-107",          // scheme khác
        "ciapp://unknown",                 // tab không có
        "ciapp://job",                     // thiếu id
        "ciapp://job/",                    // id rỗng
        "ciapp://job/a/b",                 // thừa phần
        "ciapp://build/extra",             // tab không nhận thêm phần
        "ciapp:job/j-demo-107",            // thiếu "//" nên không có host
    ])
    func rejectsInvalidLinks(text: String) throws {
        let url = try #require(URL(string: text))
        #expect(DeepLink(url: url) == nil)
    }

    /// Dựng URL rồi phân tích lại phải ra đúng link ban đầu, kể cả id có ký tự đặc biệt.
    @Test(arguments: [
        DeepLink.job(id: "j-demo-107"),
        .job(id: "build 42#ios"),
        .tab(.jobs),
        .tab(.settings),
    ])
    func roundTrips(link: DeepLink) {
        #expect(DeepLink(url: link.url) == link)
    }

    @Test func buildsExpectedURL() {
        #expect(DeepLink.job(id: "j-demo-107").url.absoluteString == "ciapp://job/j-demo-107")
        #expect(DeepLink.tab(.build).url.absoluteString == "ciapp://build")
    }
}
