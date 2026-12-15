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

    /// Một phần của màn hình, tải song song với các phần khác (Bài 26).
    /// Mỗi phần mang kết quả RIÊNG: phần này lỗi không làm mất dữ liệu của phần kia.
    private enum Part: Sendable {
        case health(Result<ServerHealth, any Error>)
        case status(Result<ServerStatus, any Error>)
        case stats(Result<JobPage, any Error>)
    }

    /// Tải tình trạng máy chủ, job đang chạy và (nếu đến hạn) thống kê, CẢ BA CÙNG LÚC.
    ///
    /// Trước Bài 26 dùng `async let` cho health và status rồi mới tải thống kê. `async let` hợp khi số
    /// việc cố định và cần tất cả cùng thành công; ở đây số việc thay đổi (thống kê chỉ tải mỗi phút)
    /// và mỗi phần được hiện độc lập, nên dùng `withTaskGroup`: task con nào xong trước thì nhận trước,
    /// lỗi của từng phần được gom lại thay vì làm hỏng cả lần tải.
    ///
    /// Thống kê tải lại khi đã quá `AppConfig.Stats.refreshInterval` (hoặc `forceStats`: kéo để làm mới).
    public func load(now: Date = .now, forceStats: Bool = false) async {
        let includeStats = forceStats || statsLoadedAt.map { now.timeIntervalSince($0) >= AppConfig.Stats.refreshInterval } ?? true
        let api = api
        // Task con chạy song song, ngoài main actor. Chúng chỉ trả dữ liệu (`Sendable`); gán vào
        // thuộc tính của ViewModel thì làm ở đây, trên main actor, sau khi nhận kết quả.
        let parts = await withTaskGroup(of: Part.self) { group in
            group.addTask { await .health(Concurrently.capture { try await api.health() }) }
            group.addTask { await .status(Concurrently.capture { try await api.status() }) }
            if includeStats {
                group.addTask {
                    await .stats(Concurrently.capture {
                        try await api.jobs(state: nil, before: nil, limit: AppConfig.Stats.jobCount)
                    })
                }
            }
            var parts: [Part] = []
            for await part in group {
                parts.append(part)
            }
            return parts
        }

        var healthError: (any Error)?
        var statusError: (any Error)?
        for part in parts {
            switch part {
            case .health(.success(let newHealth)):
                // Chỉ gán khi dữ liệu thật sự đổi: gán giá trị bằng hệt vẫn làm @Observable báo
                // "đã đổi" và SwiftUI vẽ lại cả màn hình mỗi 5 giây (tốn pin, VoiceOver bị giật).
                if health != newHealth { health = newHealth }
            case .health(.failure(let error)):
                healthError = error
            case .status(.success(let newStatus)):
                if status != newStatus { status = newStatus }
            case .status(.failure(let error)):
                statusError = error
            case .stats(.success(let page)):
                let newStats = BuildStats(jobs: page.jobs, now: now)
                if stats != newStats { stats = newStats }   // như trên: không vẽ lại khi không đổi
                statsLoadedAt = now
            case .stats(.failure):
                // Giữ số liệu cũ (nếu có). Không ghi đè `errorMessage`: mất mạng thì health/status
                // cũng lỗi và dòng báo lỗi đã hiện; thống kê chỉ là phần phụ của màn hình.
                break
            }
        }
        // Thứ tự cố định (health trước), không theo task nào xong trước: cùng lỗi thì cùng câu báo.
        errorMessage = (healthError ?? statusError).map(describe)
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
