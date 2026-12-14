import Foundation
import Observation

// Tách khỏi StatusView.swift để không phụ thuộc SwiftUI: Package.swift biên dịch file này
// và chạy unit test trên Windows/Linux (xem docs/test-tren-windows.md).

/// ViewModel tab "Máy chủ": tình trạng máy chủ, các dịch vụ, job đang chạy và hàng đợi.
@MainActor
@Observable
final class StatusViewModel {
    private(set) var health: ServerHealth?
    private(set) var status: ServerStatus?
    private(set) var errorMessage: String?

    private let api: any CIAPI

    init(api: any CIAPI) {
        self.api = api
    }

    /// Gọi hai API CÙNG LÚC bằng `async let`, nhanh gấp đôi so với gọi lần lượt.
    func load() async {
        async let healthRequest = api.health()   // đặt tên khác thuộc tính `health` để khỏi nhầm
        async let statusRequest = api.status()
        do {
            let (newHealth, newStatus) = try await (healthRequest, statusRequest)
            // Chỉ gán khi dữ liệu thật sự đổi: gán giá trị bằng hệt vẫn làm @Observable báo
            // "đã đổi" và SwiftUI vẽ lại cả màn hình mỗi 5 giây (tốn pin, VoiceOver bị giật).
            if self.health != newHealth { self.health = newHealth }
            if self.status != newStatus { self.status = newStatus }
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    func promote(_ job: Job) async {
        do {
            _ = try await api.promote(id: job.id)
            await load()
        } catch {
            errorMessage = describe(error)
        }
    }
}
