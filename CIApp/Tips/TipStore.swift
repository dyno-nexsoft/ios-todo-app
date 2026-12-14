import CIFeatures
import CIShared
import Foundation
import Observation
import StoreKit

// `PurchaseAction` (`@Environment(\.purchase)`) nằm ở phần StoreKit dành cho SwiftUI: chỉ thấy được
// khi file import cả StoreKit lẫn SwiftUI.
import SwiftUI

/// Mục "Ủng hộ tác giả": tải ba gói từ App Store, mua, và nhận giao dịch hoàn tất ngoài app.
///
/// Dùng StoreKit 2 (iOS 15+): mọi hàm là `async`, giao dịch trả về kèm chữ ký của App Store
/// (`VerificationResult`) mà StoreKit đã kiểm tra sẵn trên máy.
///
/// Tạo MỘT lần khi app khởi động (CIApp.swift) và sống suốt vòng đời app: phải nghe
/// `Transaction.updates` ngay từ đầu, nếu không có thể bỏ lỡ giao dịch.
/// Logic trạng thái nằm trong `TipState` (TipState.swift) để test được trên Windows.
@MainActor
@Observable
final class TipStore {
    /// Các gói đã tải, xếp từ nhỏ đến lớn. `Product` chứa tên đã dịch và giá theo vùng
    /// (`displayPrice`), nên app không viết cứng giá nào.
    private(set) var products: [Product] = []
    private(set) var state = TipState()

    /// Vòng lặp nghe `Transaction.updates`. Không cần huỷ: store sống cùng app.
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var isLoading = false

    // MARK: - Giao dịch hoàn tất ngoài app

    /// Bắt đầu nghe các giao dịch KHÔNG đến từ nút mua của app: Ask to Buy được phụ huynh duyệt,
    /// mua trên máy khác, hoặc giao dịch chưa `finish()` từ lần mở app trước (ví dụ app bị tắt
    /// ngay sau khi trả tiền). StoreKit giao lại những giao dịch chưa xong ngay sau khi app mở,
    /// nên phải gọi hàm này lúc khởi động.
    func listenForTransactions() {
        guard updatesTask == nil else { return }
        // `Task.detached`: vòng lặp chạy ngoài main thread, chỉ quay về main actor khi cập nhật
        // trạng thái. `Transaction.updates` là AsyncSequence không bao giờ kết thúc.
        // `[weak self]`: vòng lặp không giữ store sống mãi.
        updatesTask = Task.detached { [weak self] in
            for await update in StoreKit.Transaction.updates {
                await self?.handle(update)
            }
        }
    }

    private func handle(_ update: VerificationResult<StoreKit.Transaction>) async {
        switch update {
        case .verified(let transaction):
            state.receiveUpdate(productID: transaction.productID, isVerified: true,
                                isRevoked: transaction.revocationDate != nil)
            await transaction.finish()
        case .unverified(let transaction, _):
            // Chữ ký không hợp lệ: không cảm ơn và không `finish()`. Giao dịch nằm lại trong
            // `Transaction.unfinished`, giống cách làm trong code mẫu của Apple.
            state.receiveUpdate(productID: transaction.productID, isVerified: false,
                                isRevoked: transaction.revocationDate != nil)
        }
    }

    // MARK: - Tải gói

    /// Tải ba gói từ App Store (hoặc từ cửa hàng giả `Config/Products.storekit` khi chạy thử).
    /// Gọi mỗi lần mở tab Cài đặt; đã tải được rồi thì thôi.
    func loadProducts() async {
        guard !isLoading, state.loadState != .loaded else { return }
        isLoading = true
        defer { isLoading = false }
        state.loadState = .loading

        let loaded: [Product]
        do {
            loaded = try await Product.products(for: TipProduct.allIDs)
        } catch {
            // Lỗi (mất mạng, chưa đăng nhập App Store…) cũng coi như không có gói nào
            loaded = []
        }
        products = TipProduct.ordered(loaded, id: \.id)
        state.productsLoaded(count: products.count)
    }

    // MARK: - Mua

    /// Mua một gói. `purchaseAction` là `@Environment(\.purchase)` của SwiftUI: Apple khuyên dùng nó
    /// thay cho `product.purchase()` vì nó tự tìm cửa sổ để hiện hộp thoại xác nhận của App Store.
    func purchase(_ product: Product, with purchaseAction: PurchaseAction) async {
        guard state.beginPurchase(of: product.id) else { return }
        let outcome: TipPurchaseOutcome
        do {
            let result = try await purchaseAction(product)
            outcome = await Self.finishPurchase(result)
        } catch StoreKitError.userCancelled {
            outcome = .userCancelled
        } catch {
            outcome = .failed
        }
        state.endPurchase(outcome)
    }

    /// Đổi kết quả mua của StoreKit thành `TipPurchaseOutcome`. Giao dịch hợp lệ thì `finish()`.
    ///
    /// Với gói consumable, `finish()` báo cho App Store "app đã giao hàng" (ở đây: lời cảm ơn).
    /// Chưa `finish()` thì StoreKit coi như chưa giao và đưa lại giao dịch qua `Transaction.updates`
    /// ở lần mở app sau. `nonisolated`: không đụng trạng thái của store, unit test gọi trực tiếp.
    nonisolated static func finishPurchase(_ result: Product.PurchaseResult) async -> TipPurchaseOutcome {
        switch result {
        case .success(.verified(let transaction)):
            await transaction.finish()
            return .verified
        case .success(.unverified):
            return .unverified
        case .userCancelled:
            return .userCancelled
        case .pending:
            // Giao dịch xong sau (khi phụ huynh duyệt) sẽ đến qua `Transaction.updates`
            return .pending
        @unknown default:
            return .failed
        }
    }
}
