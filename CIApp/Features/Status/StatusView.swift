import CIFeatures
import CIModels
import CINetworking
import CIShared
import Observation
import SwiftUI

// StatusViewModel nằm ở StatusViewModel.swift (không phụ thuộc SwiftUI, test được trên Windows/Linux).

/// Tab "Máy chủ".
struct StatusView: View {
    @State private var model: StatusViewModel
    private let api: any CIAPI
    /// Cờ Remote Config (Bài 20): `stats_enabled` bật/tắt mục Thống kê từ Firebase Console.
    @Environment(\.featureFlags) private var featureFlags

    init(api: any CIAPI) {
        self.api = api
        _model = State(initialValue: StatusViewModel(api: api))
    }

    var body: some View {
        NavigationStack {
            List {
                if let message = model.errorMessage {
                    ErrorRow(message: message) {
                        Task { await model.load() }
                    }
                }

                if let status = model.status {
                    // Số job nằm ngay trong tiêu đề mục. (Thẻ số liệu riêng đặt trong List không
                    // co giãn chữ được, audit báo "Dynamic Type partially unsupported".)
                    jobSection("Đang chạy (\(status.running.count))", jobs: status.running,
                               empty: "Không có job nào đang chạy")
                    jobSection("Hàng đợi (\(status.queued.count))", jobs: status.queued,
                               empty: "Hàng đợi trống", canPromote: true)
                }

                if let health = model.health {
                    serverSection(health)
                    if let services = health.services, !services.isEmpty {
                        Section {
                            ForEach(services) { service in
                                ServiceRow(service: service)
                            }
                        } header: {
                            SectionHeader("Dịch vụ")
                        }
                    }
                }

                // Biểu đồ thống kê (Bài 16), ở cuối để phần trạng thái quan trọng nằm trên cùng.
                // Tắt được từ xa bằng cờ `stats_enabled` (Bài 20), mặc định bật.
                if featureFlags.statsEnabled, let stats = model.stats {
                    BuildStatsSection(stats: stats)
                }
            }
            // iPad: nội dung không rộng quá ~700 điểm (Bài 18). iPhone không đổi gì.
            .readableContentWidth()
            .overlay {
                if model.health == nil, model.status == nil, model.errorMessage == nil {
                    ProgressView("Đang tải…")
                }
            }
            .navigationTitle("Máy chủ")
            .hidesTabBarDuringAudit()
            .navigationDestination(for: Job.self) { job in
                JobDetailView(api: api, job: job)
            }
            // Kéo để làm mới thì tải lại cả thống kê (bình thường 1 phút mới tải lại một lần)
            .refreshable { await model.load(forceStats: true) }
            .task {
                if AppEnvironment.pausesAutoRefresh {
                    await model.load()   // kiểm tra trợ năng: màn hình đứng yên, không nghe luồng
                } else {
                    // Bài 32: hàng đợi cập nhật qua luồng trạng thái (SSE), tải lại định kỳ để dự phòng
                    await model.keepUpdated()
                }
            }
        }
    }

    private func jobSection(
        _ title: LocalizedStringKey,
        jobs: [Job],
        empty: LocalizedStringKey,
        canPromote: Bool = false
    ) -> some View {
        Section {
            if jobs.isEmpty {
                Text(empty)
                    .foregroundStyle(Color.secondaryText)
            }
            ForEach(jobs) { job in
                NavigationLink(value: job) {
                    JobRow(job: job)
                }
                .contextMenu { JobContextMenu(job: job) }
                // Vuốt sang trái trên job đang chờ → nút "Chạy ngay"
                .swipeActions {
                    if canPromote {
                        Button("Chạy ngay", systemImage: "bolt.fill") {
                            Task { await model.promote(job) }
                        }
                        .tint(.brand)
                    }
                }
            }
        } header: {
            SectionHeader(title)
                // Số job trong ngoặc đổi: chữ số cuộn lên/xuống thay vì nhảy (Bài 19).
                // Giảm chuyển động thì chỉ mờ chéo.
                .contentTransition(motion.numberTransition(jobs.count))
                .animation(motion.change, value: jobs.count)
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: MotionLevel { .current(reduceMotion: reduceMotion) }
    @Environment(\.locale) private var locale

    private func serverSection(_ health: ServerHealth) -> some View {
        Section {
            if let hostname = health.hostname {
                LabeledContent("Tên máy") {
                    Text(verbatim: hostname).foregroundStyle(Color.secondaryText)
                }
            }
            if let version = health.appVersion {
                LabeledContent("Phiên bản máy chủ") {
                    Text(verbatim: version).foregroundStyle(Color.secondaryText)
                }
            }
            if let uptime = health.uptimeSeconds {
                LabeledContent("Đã chạy liên tục") {
                    Text(verbatim: JobFormat.duration(TimeInterval(uptime), locale: locale))
                        .foregroundStyle(Color.secondaryText)
                }
            }
        } header: {
            SectionHeader("Máy chủ")
        }
    }
}

/// Một dịch vụ: tên và trạng thái hoạt động / gián đoạn.
struct ServiceRow: View {
    let service: ServerHealth.Service

    var body: some View {
        LabeledContent {
            // HStack chứ không `Label`: trên màn hình rộng (iPad dựng dọc, iOS 27) `Label` làm giá trị của
            // `LabeledContent` trong List làm mỗi dòng cao gần 260 điểm, phía dưới trống trơn.
            HStack(spacing: Spacing.xs) {
                Image(systemName: service.isUp ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .accessibilityHidden(true)   // như icon của Label: VoiceOver chỉ đọc chữ
                service.isUp ? Text("Hoạt động") : Text("Gián đoạn")
            }
            .foregroundStyle(service.isUp ? Color.successText : Color.dangerText)
        } label: {
            Text(verbatim: service.name)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    StatusView(api: DemoCIServer.shared)
}
