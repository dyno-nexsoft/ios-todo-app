import CIShared
import Foundation
import StoreKit
import StoreKitTest
import Testing
@testable import CIApp

/// Chỉ để tìm bundle của target test, nơi project.yml chép file `Config/Products.storekit` vào.
private final class TestBundleToken {}

/// TipStore với cửa hàng giả của StoreKit (framework StoreKitTest): không cần App Store Connect,
/// không cần mạng, không hiện hộp thoại. Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode).
///
/// `.serialized`: cửa hàng giả là chung cho cả máy, hai test chạy song song sẽ giẫm lên nhau.
@Suite(.serialized)
struct TipStoreKitTests {
    /// Phiên cửa hàng giả, sống tới hết mỗi test (Swift Testing tạo struct mới cho từng test).
    let session: SKTestSession

    init() throws {
        let bundle = Bundle(for: TestBundleToken.self)
        let url = try #require(bundle.url(forResource: "Products", withExtension: "storekit"),
                               "Không thấy Products.storekit trong bundle test: xem sources của CIAppTests trong project.yml")
        // `contentsOf:` đọc thẳng file, không phụ thuộc cấu hình StoreKit của scheme
        session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true   // không hiện hộp thoại xác nhận mua
        session.clearTransactions()     // bỏ giao dịch của lần chạy trước
    }

    @Test func loadsThreeConsumablesInOrder() async {
        let store = await TipStore()
        await store.loadProducts()

        #expect(await store.state.loadState == .loaded)
        let products = await store.products
        #expect(products.map(\.id) == TipProduct.allIDs)
        for product in products {
            #expect(product.type == .consumable)
            #expect(!product.displayName.isEmpty)
            #expect(!product.displayPrice.isEmpty)
        }
        // Giá khai báo trong Products.storekit
        let expectedPrices: [Decimal] = [25000, 49000, 99000]
        #expect(products.map(\.price) == expectedPrices)
    }

    /// Mua thành công: giao dịch hợp lệ được `finish()`, không còn trong `Transaction.unfinished`.
    @Test func verifiedPurchaseIsFinished() async throws {
        // Xcode 26.6 có báo cáo `buyProduct` ném `StoreKitError.notEntitled` dù cửa hàng giả đúng
        // (Apple Developer Forums, thread 836842). Chỉ lỗi ĐÚNG loại đó được ghi là "lỗi đã biết";
        // mọi lỗi khác và mọi #expect sai vẫn làm test đỏ. Hết lỗi thì test vẫn xanh như thường.
        // `try`: bản `withKnownIssue` có `matching:` là hàm `rethrows`, phải gọi bằng `try` vì closure ném lỗi.
        try await withKnownIssue("SKTestSession.buyProduct báo notEntitled trên Xcode 26.6", isIntermittent: true) {
            let transaction = try await session.buyProduct(identifier: TipProduct.medium)
            #expect(transaction.productID == TipProduct.medium)

            let outcome = await TipStore.finishPurchase(.success(.verified(transaction)))
            #expect(outcome == .verified)
            let unfinished = await unfinishedTransactionIDs()
            #expect(!unfinished.contains(transaction.id))
        } matching: { issue in
            guard case .errorCaught(let error) = issue.kind,
                  let storeKitError = error as? StoreKitError,
                  case .notEntitled = storeKitError
            else { return false }
            return true
        }
    }

    /// Huỷ và chờ duyệt (Ask to Buy): không có giao dịch nào để `finish()`.
    @Test func cancelledAndPendingPurchases() async {
        #expect(await TipStore.finishPurchase(.userCancelled) == .userCancelled)
        #expect(await TipStore.finishPurchase(.pending) == .pending)
    }

    private func unfinishedTransactionIDs() async -> [UInt64] {
        var ids: [UInt64] = []
        for await result in StoreKit.Transaction.unfinished {
            ids.append(result.unsafePayloadValue.id)
        }
        return ids
    }
}
