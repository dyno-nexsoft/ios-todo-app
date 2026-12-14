import Foundation

/// Mã của ba gói "Ủng hộ tác giả" (mua trong app, loại consumable).
///
/// Mã phải trùng với cửa hàng giả `Config/Products.storekit` (Simulator, unit test, UI test) và với
/// App Store Connect (khi bán thật). Tên và giá KHÔNG nằm ở đây: StoreKit trả về tên đã dịch và
/// giá theo vùng của tài khoản App Store.
///
/// Nằm trong CIShared để UI test tìm đúng dòng của từng gói (xem LaunchArgument.swift).
public enum TipProduct {
    public static let small = "io.github.dynonexsoft.ciapp.tip.small"
    public static let medium = "io.github.dynonexsoft.ciapp.tip.medium"
    public static let large = "io.github.dynonexsoft.ciapp.tip.large"

    /// Thứ tự hiển thị: gói nhỏ ở trên cùng.
    public static let allIDs = [small, medium, large]

    /// Xếp các gói StoreKit trả về theo `allIDs` và bỏ gói lạ.
    /// `Product.products(for:)` không giữ thứ tự của danh sách mã truyền vào.
    public static func ordered<Item>(_ items: [Item], id: (Item) -> String) -> [Item] {
        allIDs.compactMap { wanted in items.first { id($0) == wanted } }
    }
}
