import CIFeatures
import CIShared
import StoreKit
import SwiftUI

/// Mục "Ủng hộ tác giả" trong Cài đặt: ba gói mua trong app (consumable), tên và giá lấy từ StoreKit.
/// SettingsView gọi `TipStore.loadProducts()` khi mở tab.
struct TipSection: View {
    @Environment(TipStore.self) private var tips

    /// Cách mua mà Apple khuyên dùng trong SwiftUI (iOS 17+): tự tìm cửa sổ để hiện hộp thoại
    /// xác nhận của App Store.
    @Environment(\.purchase) private var purchase

    var body: some View {
        Section {
            switch tips.state.loadState {
            case .loading:
                HStack(spacing: Spacing.sm) {
                    ProgressView()
                    Text("Đang tải các gói…")
                        .foregroundStyle(Color.secondaryText)
                }
            case .unavailable:
                Text("Chưa tải được sản phẩm.")
                    .foregroundStyle(Color.secondaryText)
                    .accessibilityIdentifier(AccessibilityID.tipsUnavailable)
            case .loaded:
                ForEach(tips.products) { product in
                    productRow(product)
                }
            }

            if let notice = tips.state.notice {
                noticeRow(notice)
                    .accessibilityIdentifier(AccessibilityID.tipNotice)
            }
        } header: {
            SectionHeader("Ủng hộ tác giả")
        } footer: {
            SectionHeader("App miễn phí và mã nguồn mở. Nếu thấy app có ích, bạn có thể mời tác giả một ly cà phê. Ủng hộ không mở thêm chức năng nào.", isFooter: true)
        }
    }

    private func productRow(_ product: Product) -> some View {
        let isPurchasing = tips.state.purchasingID == product.id
        return Button {
            Task { await tips.purchase(product, with: purchase) }
        } label: {
            LabeledContent {
                if isPurchasing {
                    ProgressView()
                } else {
                    // Giá đã định dạng theo vùng của tài khoản App Store, ví dụ "25.000 ₫" hay "$0.99"
                    Text(verbatim: product.displayPrice)
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.tint)
                }
            } label: {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    // Tên và mô tả do App Store trả về, đã theo ngôn ngữ của người dùng
                    Text(verbatim: product.displayName)
                    Text(verbatim: product.description)
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryText)
                }
            }
        }
        .foregroundStyle(.primary)
        // Đang mua một gói thì khoá cả ba dòng, tránh bấm mua hai lần
        .disabled(tips.state.purchasingID != nil)
        .accessibilityIdentifier(AccessibilityID.tip(product.id))
    }

    @ViewBuilder
    private func noticeRow(_ notice: TipNotice) -> some View {
        switch notice {
        case .thanks:
            Label("Cảm ơn bạn đã ủng hộ!", systemImage: "heart.fill")
                .foregroundStyle(Color.successText)
        case .pending:
            Label("Giao dịch đang chờ duyệt. App sẽ cảm ơn bạn khi giao dịch hoàn tất.", systemImage: "clock")
                .foregroundStyle(Color.secondaryText)
        case .unverified:
            Label("App Store không xác minh được giao dịch này.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(Color.dangerText)
        case .failed:
            Label("Chưa mua được. Bạn thử lại sau nhé.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(Color.dangerText)
        }
    }
}

#Preview {
    Form {
        TipSection()
    }
    .environment(TipStore())
}
