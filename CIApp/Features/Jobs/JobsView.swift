import SwiftUI

/// Tab "Job": danh sách job mới nhất, lọc theo trạng thái, kéo để làm mới, cuộn để tải thêm.
struct JobsView: View {
    /// `@State` giữ ViewModel suốt vòng đời của View (không bị tạo lại mỗi lần vẽ).
    @State private var model: JobsViewModel

    /// - Parameter cache: bộ nhớ offline của máy chủ đang kết nối (Bài 15), `nil` = không lưu.
    init(api: any CIAPI, cache: OfflineCache? = nil) {
        // `_model`: gán giá trị ban đầu cho property wrapper @State trong init.
        // Mỗi lần tải danh sách, ViewModel gửi bản tóm tắt cho widget (Bài 11).
        _model = State(initialValue: JobsViewModel(
            api: api, summaryPublisher: WidgetSummaryPublisher(), cache: cache))
    }

    /// Các màn đã đẩy vào tab này nằm trong router, để deep link mở được chi tiết job từ ngoài.
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        // NavigationStack(path:): ngăn xếp màn hình là mảng `router.jobsPath`. Chạm vào dòng thì
        // SwiftUI thêm phần tử vào mảng; deep link gán thẳng mảng mới (AppRouter.open).
        NavigationStack(path: $router.jobsPath) {
            List {
                if let savedAt = model.cachedAt, let message = model.errorMessage {
                    // Không tải được bản mới nhưng có danh sách đã lưu (Bài 15)
                    OfflineBanner(savedAt: savedAt, message: message) {
                        Task { await model.load() }
                    }
                } else if let message = model.errorMessage {
                    ErrorRow(message: message) {
                        Task { await model.load() }
                    }
                }

                ForEach(model.jobs) { job in
                    // NavigationLink(value:): chạm vào thì đẩy màn hình ứng với giá trị này
                    // (khai báo ở .navigationDestination bên dưới).
                    NavigationLink(value: AppRouter.JobsRoute.job(job)) {
                        JobRow(job: job)
                    }
                    .accessibilityIdentifier(AccessibilityID.job(job.id))
                    // .task chạy khi dòng xuất hiện trên màn hình → gần cuối danh sách thì tải thêm
                    .task { await model.loadMoreIfNeeded(after: job) }
                }

                if model.isLoadingMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Job")
            .hidesTabBarDuringAudit()
            .navigationDestination(for: AppRouter.JobsRoute.self) { route in
                switch route {
                case .job(let job):
                    JobDetailView(api: api, job: job)
                case .jobID(let id):
                    JobLoaderView(api: api, jobID: id)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    filterMenu
                }
            }
            .overlay { emptyState }
            // Kéo xuống để làm mới. `refreshable` tự hiện vòng xoay tới khi hàm async chạy xong.
            .refreshable { await model.load() }
            // `.task`: chạy khi View xuất hiện, TỰ HUỶ khi View biến mất (chuyển tab, đóng app).
            .task {
                if !model.hasLoaded { await model.load() }
                // Tự làm mới định kỳ để thấy job đổi trạng thái
                while !Task.isCancelled {
                    try? await Task.sleep(for: AppConfig.Refresh.jobList)
                    await model.refreshHead()
                }
            }
        }
    }

    /// `api` để màn chi tiết dùng chung client với danh sách.
    @Environment(ServerStore.self) private var store
    private var api: any CIAPI { store.api }

    /// Nút lọc ở góc phải: Menu chứa Picker, chọn xong menu tự đóng.
    private var filterMenu: some View {
        Menu {
            Picker("Lọc theo trạng thái", selection: $model.filter) {
                ForEach(JobsViewModel.filterOptions, id: \.self) { option in
                    if let option {
                        Label { Text(option.title) } icon: { Image(systemName: option.systemImage) }
                            .tag(option as JobState?)
                    } else {
                        Text("Tất cả").tag(JobState?.none)
                    }
                }
            }
        } label: {
            Label("Lọc", systemImage: model.filter == nil
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityIdentifier(AccessibilityID.filterMenu)
    }

    /// Màn hình trống: đang tải lần đầu, hoặc không có job nào khớp bộ lọc.
    @ViewBuilder
    private var emptyState: some View {
        if model.jobs.isEmpty, model.errorMessage == nil {
            if !model.hasLoaded {
                ProgressView("Đang tải…")
            } else {
                ContentUnavailableView(
                    "Không có job nào",
                    systemImage: "tray",
                    description: Text("Thử chọn bộ lọc khác hoặc kéo xuống để làm mới."))
            }
        }
    }
}

#Preview {
    JobsView(api: DemoCIServer.shared)
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
        .environment(AppRouter())
}
