import Foundation
import Testing
@testable import CIFeatures
@testable import CIShared

// Bài 13: mục "Ủng hộ tác giả". Phần logic không dính StoreKit (TipProduct, TipState),
// nên chạy được cả bằng `swift test` trên Windows. Phần StoreKit thật: TipStoreKitTests.swift.

struct TipProductTests {
    /// StoreKit trả gói theo thứ tự bất kỳ và có thể kèm gói lạ: app xếp lại nhỏ → lớn.
    @Test func ordersProductsSmallToLarge() {
        let fromStoreKit = [TipProduct.large, "io.github.khac.goi-la", TipProduct.small, TipProduct.medium]
        #expect(TipProduct.ordered(fromStoreKit) { $0 } == TipProduct.allIDs)
    }

    /// Thiếu gói nào (chưa duyệt trên App Store Connect) thì chỉ hiện các gói còn lại.
    @Test func keepsOnlyLoadedProducts() {
        #expect(TipProduct.ordered([TipProduct.large, TipProduct.small]) { $0 } == [TipProduct.small, TipProduct.large])
        #expect(TipProduct.ordered([String]()) { $0 }.isEmpty)
    }

    @Test func productIDsAreUnderAppBundleID() {
        #expect(TipProduct.allIDs.count == 3)
        #expect(Set(TipProduct.allIDs).count == 3)
        #expect(TipProduct.allIDs.allSatisfy { $0.hasPrefix("io.github.dynonexsoft.ciapp.tip.") })
    }
}

struct TipStateTests {
    @Test func startsLoading() {
        let state = TipState()
        #expect(state.loadState == .loading)
        #expect(state.purchasingID == nil)
        #expect(state.notice == nil)
    }

    /// Bản cài bằng Sideloadly với Apple ID miễn phí: StoreKit không trả gói nào.
    @Test func noProductsMeansUnavailable() {
        var state = TipState()
        state.productsLoaded(count: 0)
        #expect(state.loadState == .unavailable)
        state.productsLoaded(count: 3)
        #expect(state.loadState == .loaded)
    }

    @Test(arguments: [
        (TipPurchaseOutcome.verified, TipNotice?.some(.thanks)),
        (.unverified, .unverified),
        (.pending, .pending),
        (.failed, .failed),
        (.userCancelled, nil),   // tự bấm Huỷ: không báo gì
    ])
    func mapsOutcomeToNotice(outcome: TipPurchaseOutcome, notice: TipNotice?) {
        #expect(TipNotice(outcome) == notice)

        var state = TipState()
        // Gán ra biến trước: #expect không gọi được hàm `mutating`
        let started = state.beginPurchase(of: TipProduct.small)
        #expect(started)
        #expect(state.purchasingID == TipProduct.small)
        state.endPurchase(outcome)
        #expect(state.purchasingID == nil)
        #expect(state.notice == notice)
    }

    /// Đang mua một gói thì không bắt đầu mua gói khác (bấm liên tiếp hai dòng).
    @Test func refusesSecondPurchaseWhileBusy() {
        var state = TipState()
        let first = state.beginPurchase(of: TipProduct.small)
        let second = state.beginPurchase(of: TipProduct.large)
        #expect(first)
        #expect(!second)
        #expect(state.purchasingID == TipProduct.small)
    }

    /// Mua lần mới thì xoá lời cảm ơn của lần trước.
    @Test func newPurchaseClearsOldNotice() {
        var state = TipState()
        _ = state.beginPurchase(of: TipProduct.small)
        state.endPurchase(.verified)
        #expect(state.notice == .thanks)
        _ = state.beginPurchase(of: TipProduct.medium)
        #expect(state.notice == nil)
    }

    /// Giao dịch đến từ `Transaction.updates` (ví dụ Ask to Buy được duyệt): chỉ cảm ơn khi hợp lệ.
    @Test func thanksForVerifiedUpdate() {
        var state = TipState()
        _ = state.beginPurchase(of: TipProduct.medium)
        state.endPurchase(.pending)
        state.receiveUpdate(productID: TipProduct.medium, isVerified: true, isRevoked: false)
        #expect(state.notice == .thanks)
    }

    @Test(arguments: [
        (TipProduct.small, false, false),          // chữ ký không hợp lệ
        (TipProduct.small, true, true),            // đã hoàn tiền
        ("io.github.khac.goi-la", true, false),    // không phải gói ủng hộ
    ])
    func ignoresOtherUpdates(productID: String, isVerified: Bool, isRevoked: Bool) {
        var state = TipState()
        state.receiveUpdate(productID: productID, isVerified: isVerified, isRevoked: isRevoked)
        #expect(state.notice == nil)
    }
}
