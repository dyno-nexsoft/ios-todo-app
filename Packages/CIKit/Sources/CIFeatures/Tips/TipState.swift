import CIShared
import Foundation

// Mục "Ủng hộ tác giả" (Bài 13): phần logic KHÔNG dính StoreKit, nên unit test chạy được cả bằng
// `swift test` trên Windows. Phần gọi StoreKit nằm trong TipStore.swift.

/// Trạng thái tải danh sách gói.
public enum TipLoadState: Equatable, Sendable {
    case loading
    case loaded
    /// StoreKit không trả về gói nào: chưa có sản phẩm trên App Store Connect, không có mạng,
    /// hoặc bản cài bằng Sideloadly với Apple ID miễn phí (không mua thật được).
    case unavailable
}

/// Kết quả một lần mua, đã bỏ chi tiết của StoreKit (`Product.PurchaseResult`).
public enum TipPurchaseOutcome: Equatable, Sendable {
    /// Đã trả tiền và giao dịch được xác minh: chữ ký của App Store hợp lệ.
    case verified
    /// Đã trả tiền nhưng chữ ký không hợp lệ (giao dịch có thể bị làm giả).
    case unverified
    /// Người dùng bấm Huỷ trên hộp thoại xác nhận của Apple.
    case userCancelled
    /// Chờ duyệt: Ask to Buy (phụ huynh duyệt), hoặc ngân hàng cần xác nhận thêm.
    case pending
    /// StoreKit báo lỗi: mất mạng, chưa đăng nhập App Store…
    case failed
}

/// Dòng thông báo hiện dưới các gói sau khi mua.
public enum TipNotice: Equatable, Sendable {
    case thanks
    case pending
    case unverified
    case failed

    /// Người dùng tự huỷ thì không cần báo gì: trả về `nil`.
    public init?(_ outcome: TipPurchaseOutcome) {
        switch outcome {
        case .verified: self = .thanks
        case .unverified: self = .unverified
        case .pending: self = .pending
        case .failed: self = .failed
        case .userCancelled: return nil
        }
    }
}

/// Trạng thái của mục Ủng hộ mà giao diện hiển thị. `TipStore` giữ một giá trị kiểu này và
/// chỉ đổi nó qua các hàm dưới đây, nên test được mọi bước mà không cần StoreKit.
public struct TipState: Equatable, Sendable {
    public var loadState: TipLoadState = .loading
    /// Mã gói đang mua: dòng đó hiện vòng xoay, các dòng khác bị khoá.
    public private(set) var purchasingID: String?
    public private(set) var notice: TipNotice?

    public init() {}

    /// Tải xong danh sách gói (`count` gói, có thể là 0).
    public mutating func productsLoaded(count: Int) {
        loadState = count > 0 ? .loaded : .unavailable
    }

    /// Bắt đầu mua. Trả về `false` khi đang mua một gói khác (bấm liên tiếp hai dòng).
    public mutating func beginPurchase(of productID: String) -> Bool {
        guard purchasingID == nil else { return false }
        purchasingID = productID
        notice = nil
        return true
    }

    /// Mua xong (thành công, huỷ, chờ duyệt hay lỗi).
    public mutating func endPurchase(_ outcome: TipPurchaseOutcome) {
        purchasingID = nil
        notice = TipNotice(outcome)
    }

    /// Một giao dịch đến từ `Transaction.updates`: hoàn tất NGOÀI luồng mua của app, ví dụ phụ
    /// huynh vừa duyệt Ask to Buy, hoặc app bị tắt giữa chừng và giao dịch được giao lại khi mở app.
    /// Chỉ cảm ơn khi giao dịch hợp lệ, chưa bị hoàn tiền và đúng là một gói ủng hộ.
    public mutating func receiveUpdate(productID: String, isVerified: Bool, isRevoked: Bool) {
        guard isVerified, !isRevoked, TipProduct.allIDs.contains(productID) else { return }
        notice = .thanks
    }
}
