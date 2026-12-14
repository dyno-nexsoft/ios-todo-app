import Observation
import SwiftUI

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

/// Tab "Máy chủ".
struct StatusView: View {
    @State private var model: StatusViewModel
    /// Cỡ chữ người dùng chọn. Cỡ "trợ năng" (rất lớn) thì xếp thẻ theo chiều dọc.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let api: any CIAPI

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
                    // Hai thẻ số liệu (StatCard từ Design System, Bài 6)
                    Section {
                        // AnyLayout: đổi HStack ↔ VStack mà không dựng lại các View con.
                        // Hai thẻ nằm ngang với chữ rất lớn thì bị cắt chữ ("Text clipped").
                        let layout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: Spacing.sm))
                            : AnyLayout(HStackLayout(spacing: Spacing.sm))
                        layout {
                            StatCard(title: "Đang chạy", value: status.running.count,
                                     systemImage: JobState.running.systemImage)
                            StatCard(title: "Đang chờ", value: status.queued.count,
                                     systemImage: JobState.queued.systemImage, tint: .secondaryText)
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    jobSection("Đang chạy", jobs: status.running, empty: "Không có job nào đang chạy")
                    jobSection("Hàng đợi", jobs: status.queued, empty: "Hàng đợi trống", canPromote: true)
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
            }
            .overlay {
                if model.health == nil, model.status == nil, model.errorMessage == nil {
                    ProgressView("Đang tải…")
                }
            }
            .navigationTitle("Máy chủ")
            .navigationDestination(for: Job.self) { job in
                JobDetailView(api: api, job: job)
            }
            .refreshable { await model.load() }
            .task {
                while !Task.isCancelled {
                    await model.load()
                    try? await Task.sleep(for: .seconds(5))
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
        }
    }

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
                    Text(verbatim: JobFormat.duration(TimeInterval(uptime)))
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
            Label {
                service.isUp ? Text("Hoạt động") : Text("Gián đoạn")
            } icon: {
                Image(systemName: service.isUp ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(service.isUp ? Color.successText : Color.dangerText)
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
