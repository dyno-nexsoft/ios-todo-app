import CIFeatures
import CIModels
import CINetworking
import CIShared
import SwiftUI

/// Tab "Job": danh sách job mới nhất, tìm kiếm, lọc theo trạng thái, kéo để làm mới, cuộn để tải thêm.
struct JobsView: View {
    /// `@State` giữ ViewModel suốt vòng đời của View (không bị tạo lại mỗi lần vẽ).
    @State private var model: JobsViewModel

    /// - Parameters:
    ///   - cache: bộ nhớ offline của máy chủ đang kết nối (Bài 15), `nil` = không lưu.
    ///   - telemetry: báo lên Crashlytics khi không tải được danh sách nhiều lần liền (Bài 20).
    init(api: any CIAPI, cache: OfflineCache? = nil, telemetry: Telemetry = .disabled) {
        // `_model`: gán giá trị ban đầu cho property wrapper @State trong init.
        // Mỗi lần tải danh sách, ViewModel gửi bản tóm tắt cho widget (Bài 11).
        // `displayName`: tìm theo đúng tên đang hiện trên màn hình ("Chạy test"), theo ngôn ngữ của app.
        // `spotlight`: job đã tải được ghi vào chỉ mục Spotlight, cùng tên và trạng thái đã dịch (Bài 23).
        let displayName: (Job) -> String? = { job in job.displayName.map { String(localized: $0) } }
        _model = State(initialValue: JobsViewModel(
            api: api, summaryPublisher: WidgetSummaryPublisher(), cache: cache,
            displayName: displayName,
            spotlight: JobSpotlightIndexer(
                index: CoreSpotlightIndex(),
                displayName: displayName,
                stateTitle: { String(localized: $0.title) }
            ),
            telemetry: telemetry
        ))
    }

    /// Các màn đã đẩy vào tab này nằm trong router, để deep link mở được chi tiết job từ ngoài.
    @Environment(AppRouter.self) private var router

    /// Chiều ngang đang có: `.regular` = màn hình rộng (iPad toàn màn hình, dọc hay ngang),
    /// `.compact` = hẹp (iPhone, iPad chia đôi màn hình với cửa sổ hẹp). Xem docs/bai-18-ipad.md.
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// Cờ Remote Config (Bài 20): `jobRefreshSeconds` quyết định bao lâu tự làm mới một lần.
    @Environment(\.featureFlags) private var featureFlags

    /// Cột danh sách trên iPad đang hiện hay ẩn. Bắt đầu bằng `.all`: hiện cả hai cột, kể cả khi
    /// iPad dựng dọc (mặc định `.automatic` giấu danh sách, chỉ còn "Chọn một job" trống trơn).
    /// Người dùng bấm nút ẩn/hiện cột ở góc trên thì SwiftUI tự ghi giá trị mới vào đây.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    /// Chữ trong ô tìm kiếm của cửa sổ này, giữ lại khi iOS tắt app ở nền rồi người dùng mở lại (Bài 30).
    /// `@SceneStorage` chứ không `@AppStorage`: hai cửa sổ iPad tìm hai thứ khác nhau.
    @SceneStorage(SceneRestoration.searchStorageKey) private var savedSearchText = ""

    /// Job người dùng vừa vuốt "Huỷ", đang chờ xác nhận (Bài 33). `nil` = không có hộp hỏi lại nào.
    @State private var jobToCancel: Job?

    /// Màn hình rộng: danh sách bên trái, chi tiết bên phải (Bài 18).
    private var usesSplitView: Bool {
        horizontalSizeClass == .regular || AppEnvironment.forcesSplitView
    }

    var body: some View {
        // Cả hai cách đều đọc và ghi cùng `router.jobsPath`: đổi cỡ cửa sổ iPad (rộng ↔ hẹp) vẫn
        // mở đúng job đang xem. `model` là @State của JobsView nên danh sách đã tải được giữ nguyên.
        if usesSplitView {
            splitView
        } else {
            stackView
        }
    }

    // MARK: - Màn hình hẹp (iPhone): NavigationStack

    private var stackView: some View {
        @Bindable var router = router
        // NavigationStack(path:): ngăn xếp màn hình là mảng `router.jobsPath`. Chạm vào dòng thì
        // SwiftUI thêm phần tử vào mảng; deep link gán thẳng mảng mới (AppRouter.open).
        return NavigationStack(path: $router.jobsPath) {
            jobList(inSplitView: false)
                .navigationDestination(for: AppRouter.JobsRoute.self) { route in
                    destination(for: route)
                }
        }
    }

    // MARK: - Màn hình rộng (iPad): NavigationSplitView

    /// Hai cột: danh sách job (sidebar) và chi tiết job (detail).
    ///
    /// `preferredCompactColumn` (iOS 17) chỉ có tác dụng khi split view thu lại thành một ngăn xếp
    /// (iPhone, hoặc UI test mở với `LaunchArgument.splitView`): chọn cột nằm trên cùng.
    private var splitView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: compactColumn) {
            jobList(inSplitView: true)
                // `ideal: 360`: màn hình rộng (iPad nằm ngang, iPhone Duo mở ra) thì tên job dài ("Đóng gói bản
                // phát hành") vẫn nằm trên một dòng cạnh số job. Chật thì iOS thu cột lại, không nhỏ hơn `min`.
                // `min` phải nhỏ hơn độ rộng iOS dành cho cột trái ở màn hẹp nhất: `min: 320` từng làm iPad mini dựng
                // dọc bỏ kiểu `.balanced` (danh sách đè lên chi tiết kèm lớp mờ, chọn job xong vẫn che chi tiết vì
                // `columnVisibility = .all`). Xem docs/bai-18-ipad.md.
                .navigationSplitViewColumnWidth(min: 240, ideal: 360, max: 460)
        } detail: {
            detailColumn
                // Khai báo độ rộng cho cả cột chi tiết. Không có dòng này thì trên màn hẹp (iPhone Duo mở ra mà cầm
                // dọc, khoảng 670 điểm) iOS 27 bỏ kiểu `.balanced` dù cột trái nhỏ đến đâu: danh sách đè lên chi tiết.
                // Có `min: 320` thì iOS biết hai cột vừa màn hình và đặt cạnh nhau.
                .navigationSplitViewColumnWidth(min: 320, ideal: 600)
        }
        // `.balanced`: iPad dựng dọc vẫn đặt hai cột cạnh nhau, không cho danh sách đè lên chi tiết
        .navigationSplitViewStyle(.balanced)
    }

    /// Dòng đang chọn ở cột trái = job cuối của `router.jobsPath` (xem AppRouter.selectedJobID).
    /// Chạm vào dòng: List ghi id vào đây, router đổi `jobsPath`, cột phải đổi theo.
    private var selection: Binding<String?> {
        Binding(
            get: { router.selectedJobID },
            set: { router.selectJob(id: $0, in: model.jobs) }
        )
    }

    /// Cột nằm trên cùng khi split view thu lại: có job đang mở thì chi tiết, không thì danh sách.
    /// Bấm "Quay lại" thì SwiftUI ghi `.sidebar`: bỏ chọn job, nếu không lần đọc sau lại ra `.detail`.
    private var compactColumn: Binding<NavigationSplitViewColumn> {
        Binding(
            get: { router.jobsPath.isEmpty ? NavigationSplitViewColumn.sidebar : NavigationSplitViewColumn.detail },
            set: { column in
                if column == .sidebar { router.resetJobs() }
            }
        )
    }

    /// Cột phải: chi tiết job đang chọn, hoặc lời nhắc chọn job.
    private var detailColumn: some View {
        // NavigationStack riêng cho cột phải: "Xem log", job vừa chạy lại được đẩy vào TRONG cột này,
        // danh sách bên trái vẫn đứng yên.
        NavigationStack {
            if let route = router.jobsPath.last {
                // Không dùng `.readableContentWidth()` ở cột này: cột chi tiết đã hẹp (khoảng 450–770 điểm), và
                // từ iOS 26 cột danh sách nổi đè lên mép trái cột chi tiết. Lề tự đặt bằng `contentMargins` tính từ
                // mép thật của cột nên mép trái các thẻ bị cột danh sách che mất; lề mặc định của List thì đã tính.
                destination(for: route)
            } else {
                ContentUnavailableView(
                    "Chọn một job",
                    systemImage: "list.bullet.rectangle",
                    description: Text("Chọn một job trong danh sách để xem chi tiết.")
                )
                .accessibilityIdentifier(AccessibilityID.noJobSelected)
            }
        }
        // Chọn job khác → ngăn xếp MỚI: màn log của job cũ đóng lại, và JobDetailView được tạo lại
        // với job mới (@State chỉ nhận giá trị ban đầu một lần, cùng một View thì vẫn giữ job cũ).
        .id(router.selectedJobID)
    }

    // MARK: - Phần dùng chung

    /// Danh sách job với ô tìm kiếm, nút lọc, kéo để làm mới, tự làm mới định kỳ.
    /// - Parameter inSplitView: cột trái của split view (dòng chọn được, tô sáng job đang mở).
    @ViewBuilder
    private func jobList(inSplitView: Bool) -> some View {
        if inSplitView {
            // List(selection:): dòng là NavigationLink(value: id) cùng kiểu với `selection`, nên chạm vào
            // dòng thì List ghi id vào `selection` (cách Apple dùng trong tài liệu NavigationSplitView).
            styled(List(selection: selection) { listContent(inSplitView: true) })
                // Cột trái cũng có tiêu đề lớn như danh sách thư của Mail. Mặc định cột trái của split view
                // chỉ có tiêu đề nhỏ ở giữa thanh điều hướng, kẹp giữa nút lọc và nút ẩn/hiện cột.
                .navigationBarTitleDisplayMode(.large)
        } else {
            styled(List {
                Section {
                    listContent(inSplitView: false)
                }
                // Kiểu phẳng kẻ thêm một đường phía trên dòng đầu tiên, ngay dưới ô tìm kiếm; Mail không có
                .listSectionSeparator(.hidden, edges: .top)
            })
                // Danh sách phẳng, dòng trải hết bề ngang, đường kẻ thụt vào thẳng mép chữ: như hộp thư của
                // Mail. Kiểu mặc định (.insetGrouped) gói cả danh sách vào một thẻ trắng lớn, hợp với trang
                // cài đặt hơn là một luồng job dài.
                .listStyle(.plain)
        }
    }

    /// Tiêu đề, ô tìm kiếm, nút lọc, màn trống, làm mới: giống nhau ở cả hai kiểu danh sách.
    private func styled(_ list: some View) -> some View {
        list
            // Job mới (vừa bắt đầu build) chèn vào đầu danh sách, đổi bộ lọc: các dòng trượt mượt
            // thay vì nhảy. Giảm chuyển động thì không animation (Bài 19, MotionLevel.listChange).
            .animation(MotionLevel.current(reduceMotion: reduceMotion).listChange,
                       value: model.visibleJobs.map(\.id))
            .navigationTitle("Job")
            // Ô tìm kiếm (Bài 17). `.navigationBarDrawer(displayMode: .always)`: luôn hiện dưới tiêu đề,
            // không ẩn khi cuộn, và nằm ở đầu màn hình cả trên iOS 26 (mặc định iOS 26 có thể đưa ô
            // tìm kiếm xuống cuối màn hình). Xem docs/bai-17-tim-kiem-va-chia-se.md.
            .searchable(text: $model.searchText,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text("Tên job, số job, nhánh"))
            // Khôi phục chữ tìm kiếm của lần trước, và lưu lại mỗi lần đổi (Bài 30)
            .onAppear { restoreSearchText() }
            .onChange(of: model.searchText) { _, text in
                guard AppEnvironment.restoresSceneState else { return }
                savedSearchText = SceneRestoration.searchText(text)
            }
            .hidesTabBarDuringAudit()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    filterMenu
                }
            }
            .overlay { emptyState }
            // Vuốt "Huỷ" trên một dòng: hỏi lại như trong màn chi tiết, vì huỷ không hoàn tác được (Bài 33)
            .confirmationDialog("Huỷ job này?", isPresented: isConfirmingCancel, titleVisibility: .visible,
                                presenting: jobToCancel) { job in
                Button("Huỷ job", role: .destructive) {
                    Task { await model.perform(.cancel, on: job) }
                }
                Button("Không", role: .cancel) {}
            } message: { _ in
                Text("Job đang chạy sẽ dừng ngay. Các bước đã chạy không được hoàn tác.")
            }
            // Lỗi của thao tác vuốt (chưa có API key, job vừa xong trước khi kịp huỷ…)
            .alert("Không thực hiện được", isPresented: hasActionError, presenting: model.actionError) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(verbatim: message)
            }
            // Kéo xuống để làm mới. `refreshable` tự hiện vòng xoay tới khi hàm async chạy xong.
            .refreshable { await model.refresh() }
            // Rung (Bài 19): nhẹ khi kéo làm mới xong, chọn khi đổi bộ lọc. Quy tắc ở FeedbackRules.swift.
            .sensoryFeedback(trigger: model.refreshHaptic) { _, event in event?.haptic?.sensoryFeedback }
            .sensoryFeedback(trigger: model.filter) { old, new in
                HapticRules.filterChanged(from: old, to: new)?.sensoryFeedback
            }
            // `.task`: chạy khi View xuất hiện, TỰ HUỶ khi View biến mất (chuyển tab, đóng app).
            .task {
                // Đã tải từ trước nghĩa là đang QUAY LẠI màn hình: cần tải lại ngay (xem `catchUp`)
                let returning = model.hasLoaded
                if !returning { await model.load() }
                // Cập nhật trực tiếp (Bài 32): nghe luồng trạng thái của máy chủ (SSE) để job đổi trạng thái
                // hiện ngay, và vẫn tự làm mới định kỳ để dự phòng. Khoảng chờ đọc từ Remote Config
                // (`job_refresh_seconds`, Bài 20), mặc định 5 giây; luồng đang chạy thì giãn ra 30 giây.
                // Rời màn hình thì `.task` bị huỷ: kết nối luồng đóng lại.
                await model.keepUpdated(every: featureFlags.jobRefreshInterval, catchUp: returning)
            }
    }

    /// Điền lại chữ tìm kiếm đã lưu. Ô đang có chữ (người dùng vừa gõ, quay lại từ màn chi tiết) thì giữ nguyên.
    private func restoreSearchText() {
        guard AppEnvironment.restoresSceneState, model.searchText.isEmpty, !savedSearchText.isEmpty else { return }
        model.searchText = SceneRestoration.searchText(savedSearchText)
    }

    @ViewBuilder
    private func listContent(inSplitView: Bool) -> some View {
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

        // Đang lọc thì nói rõ ngay đầu danh sách, kèm nút bỏ lọc (Bài 33). Chỉ đổi icon nút lọc thì
        // dễ quên mình đang lọc, tưởng máy chủ mất job.
        if let filter = model.filter {
            ActiveFilterRow(state: filter) { model.filter = nil }
        }

        // `visibleJobs`: danh sách đã tải, lọc theo ô tìm kiếm và bộ lọc trạng thái (Bài 17)
        ForEach(model.visibleJobs) { job in
            jobLink(job, inSplitView: inSplitView)
                // Nhấn giữ một dòng: menu chia sẻ, sao chép link job (như nhấn giữ một thư trong Mail)
                .contextMenu { JobContextMenu(job: job) }
                // Vuốt sang trái: thao tác hay dùng nhất, không phải mở màn chi tiết (như vuốt thư trong Mail)
                .swipeActions(edge: .trailing) { swipeActions(for: job) }
                .accessibilityIdentifier(AccessibilityID.job(job.id))
                // .task chạy khi dòng xuất hiện trên màn hình → gần cuối danh sách thì tải thêm
                .task { await model.loadMoreIfNeeded(after: job) }
        }

        if model.isLoadingMore {
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func jobLink(_ job: Job, inSplitView: Bool) -> some View {
        if inSplitView {
            // Giá trị là id: List(selection:) ghi id này vào `selection`
            NavigationLink(value: job.id) {
                JobRow(job: job)
            }
        } else {
            // NavigationLink(value:): chạm vào thì đẩy màn hình ứng với giá trị này
            // (khai báo ở .navigationDestination trong `stackView`).
            NavigationLink(value: AppRouter.JobsRoute.job(job)) {
                JobRow(job: job)
            }
        }
    }

    /// Nút hiện ra khi vuốt một dòng. Cùng quy tắc với menu "…" của màn chi tiết (`JobDetailViewModel`).
    /// "Huỷ" không dùng `role: .destructive`: trong List, vai trò đó khiến SwiftUI trượt dòng ra khỏi danh
    /// sách như khi xoá thư, trong khi job huỷ xong vẫn còn đó. Màu đỏ đặt bằng `tint`.
    @ViewBuilder
    private func swipeActions(for job: Job) -> some View {
        if JobDetailViewModel.canCancel(job) {
            Button("Huỷ", systemImage: "stop.circle") { jobToCancel = job }
                .tint(.red)
        }
        if JobDetailViewModel.canRetry(job) {
            Button("Chạy lại", systemImage: "arrow.clockwise") {
                Task { await model.perform(.retry, on: job) }
            }
            .tint(.blue)
        }
    }

    private var isConfirmingCancel: Binding<Bool> {
        Binding(get: { jobToCancel != nil }, set: { if !$0 { jobToCancel = nil } })
    }

    private var hasActionError: Binding<Bool> {
        Binding(get: { model.actionError != nil }, set: { if !$0 { model.actionError = nil } })
    }

    /// Màn chi tiết của một route: có sẵn dữ liệu job, hoặc mới có id (deep link, thông báo).
    @ViewBuilder
    private func destination(for route: AppRouter.JobsRoute) -> some View {
        switch route {
        case .job(let job):
            JobDetailView(api: api, job: job)
        case .jobID(let id):
            JobLoaderView(api: api, jobID: id)
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            // iOS 26: icon không viền vì nút đã nằm trong khung kính tròn (xem ToolbarSymbol)
            Label("Lọc", systemImage: ToolbarSymbol.filter(isActive: model.filter != nil))
        }
        .accessibilityIdentifier(AccessibilityID.filterMenu)
    }

    /// Màn hình trống: đang tải lần đầu, không có job nào khớp bộ lọc, hoặc tìm không thấy.
    @ViewBuilder
    private var emptyState: some View {
        if model.jobs.isEmpty, model.errorMessage == nil {
            if !model.hasLoaded {
                ProgressView("Đang tải…")
            } else {
                noJobs
            }
        } else if !model.jobs.isEmpty, model.visibleJobs.isEmpty {
            if model.isSearching {
                // Màn "Không có kết quả cho “…”" chuẩn của iOS 17, chữ đã được Apple dịch sẵn
                ContentUnavailableView.search(text: model.searchText.trimmingCharacters(in: .whitespaces))
                    .accessibilityIdentifier(AccessibilityID.noSearchResults)
            } else {
                // Đã tải nhưng không job nào đúng trạng thái đang chọn (ví dụ mất mạng, bản đã lưu không có job lỗi)
                noJobs
            }
        }
    }

    private var noJobs: some View {
        ContentUnavailableView(
            "Không có job nào",
            systemImage: "tray",
            description: Text("Thử chọn bộ lọc khác hoặc kéo xuống để làm mới.")
        )
    }
}

/// Dòng "Đang lọc: Lỗi" ở đầu danh sách, có nút bỏ lọc (Bài 33).
private struct ActiveFilterRow: View {
    let state: JobState
    let clear: () -> Void

    var body: some View {
        // Chữ lớn (cỡ trợ năng) thì nút xuống dòng dưới, không bóp chữ còn một cột hẹp
        ViewThatFits(in: .horizontal) {
            HStack { label; Spacer(); clearButton }
            VStack(alignment: .leading, spacing: Spacing.xs) { label; clearButton }
        }
        .font(.subheadline)
    }

    private var label: some View {
        Label {
            Text("Đang lọc: \(Text(state.title))")
        } icon: {
            Image(systemName: state.systemImage)
        }
        .foregroundStyle(Color.secondaryText)
        // Gắn vào chữ, không gắn vào cả dòng: identifier đặt ở khung ngoài đè lên identifier của nút bên trong
        .accessibilityIdentifier(AccessibilityID.activeFilterRow)
    }

    private var clearButton: some View {
        // `.borderless`: chỉ chữ là nút, chạm vào phần còn lại của dòng không bỏ lọc
        Button("Bỏ lọc", action: clear)
            .buttonStyle(.borderless)
            .accessibilityIdentifier(AccessibilityID.clearFilterButton)
    }
}

#Preview {
    JobsView(api: DemoCIServer.shared)
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
        .environment(AppRouter())
}
