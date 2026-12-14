import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

// Tách khỏi StatusView.swift (target app) để không phụ thuộc SwiftUI: nằm trong module CIFeatures,
// unit test chạy được trên Windows/Linux (xem docs/test-tren-windows.md).

/// ViewModel tab "Máy chủ": tình trạng máy chủ, các dịch vụ, job đang chạy và hàng đợi,
/// và số liệu cho biểu đồ thống kê (Bài 16).
@MainActor
@Observable
public final class StatusViewModel {
    public private(set) var health: ServerHealth?
    public private(set) var status: ServerStatus?
    public private(set) var errorMessage: String?
    /// Số liệu cho mục "Thống kê". `nil` khi chưa tải được lần nào.
    public private(set) var stats: BuildStats?
    /// Lúc tải thống kê gần nhất, để không tải lại 100 job mỗi 5 giây.
    @ObservationIgnored private var statsLoadedAt: Date?

    private let api: any CIAPI

    public init(api: any CIAPI) {
        self.api = api
    }

    /// Gọi hai API CÙNG LÚC bằng `async let`, nhanh gấp đôi so với gọi lần lượt.
    /// Sau đó tải thống kê nếu đã quá `AppConfig.Stats.refreshInterval` (hoặc `forceStats`: kéo để làm mới).
    public func load(now: Date = .now, forceStats: Bool = false) async {
        async let healthRequest = api.health()   // đặt tên khác thuộc tính `health` để khỏi nhầm
        async let statusRequest = api.status()
        do {
            let (newHealth, newStatus) = try await (healthRequest, statusRequest)
            // Chỉ gán khi dữ liệu thật sự đổi: gán giá trị bằng hệt vẫn làm @Observable báo
            // "đã đổi" và SwiftUI vẽ lại cả màn hình mỗi 5 giây (tốn pin, VoiceOver bị giật).
            if health != newHealth { health = newHealth }
            if status != newStatus { status = newStatus }
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
        await loadStatsIfNeeded(now: now, force: forceStats)
    }

    /// Tải các job gần nhất rồi tính số liệu cho biểu đồ (`BuildStats`).
    func loadStatsIfNeeded(now: Date = .now, force: Bool = false) async {
        if !force, let statsLoadedAt, now.timeIntervalSince(statsLoadedAt) < AppConfig.Stats.refreshInterval {
            return
        }
        do {
            let page = try await api.jobs(state: nil, before: nil, limit: AppConfig.Stats.jobCount)
            let newStats = BuildStats(jobs: page.jobs, now: now)
            if stats != newStats { stats = newStats }   // như trên: không vẽ lại khi không đổi
            statsLoadedAt = now
        } catch {
            // Giữ số liệu cũ (nếu có). Không ghi đè `errorMessage`: mất mạng thì health/status
            // cũng lỗi và dòng báo lỗi đã hiện; thống kê chỉ là phần phụ của màn hình.
        }
    }

    public func promote(_ job: Job) async {
        do {
            _ = try await api.promote(id: job.id)
            await load()
        } catch {
            errorMessage = describe(error)
        }
    }
}
