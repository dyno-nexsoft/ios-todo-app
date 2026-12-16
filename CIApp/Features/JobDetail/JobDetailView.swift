import CIFeatures
import CIModels
import CINetworking
import CIShared
import SwiftUI
import UIKit

/// Màn chi tiết một job: trạng thái, lỗi, thông tin, tham số, lệnh, nút xem log và các thao tác.
struct JobDetailView: View {
    @State private var model: JobDetailViewModel
    /// Mục "Tóm tắt bằng AI" của job lỗi (Bài 24). Bản thật hay bản giả do AppEnvironment chọn.
    @State private var aiSummary: LogSummaryViewModel
    @State private var confirmingCancel = false
    private let api: any CIAPI
    /// Để lấy bộ nhớ offline cho màn log (Bài 15). Dạng Optional: Xcode Preview không đặt store
    /// vào Environment thì nhận `nil` thay vì dừng app.
    @Environment(ServerStore.self) private var store: ServerStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Khoá Face ID (Bài 10): đang khoá thì ngừng Handoff (Bài 30). Optional như `store`, cho Xcode Preview.
    @Environment(AppLock.self) private var lock: AppLock?
    /// Ngày giờ, thời lượng định dạng theo ngôn ngữ và vùng của View (Bài 28, LocaleFormat).
    @Environment(\.locale) private var locale
    /// Job người dùng vừa tạo trong app (nút Build, "Chạy lại"): rung khi nó chạy xong (Bài 19).
    private let startedHere: Bool

    /// - Parameter startedHere: job vừa được tạo từ app (nút Build, "Chạy lại"), không phải job mở từ danh sách.
    init(api: any CIAPI, job: Job, startedHere: Bool = false) {
        self.api = api
        self.startedHere = startedHere
        _model = State(initialValue: JobDetailViewModel(api: api, job: job))
        _aiSummary = State(initialValue: LogSummaryViewModel(api: api, jobID: job.id,
                                                             summarizer: AppEnvironment.logSummarizer))
    }

    private var job: Job { model.job }

    var body: some View {
        List {
            header

            if let message = model.errorMessage {
                ErrorRow(message: message)
            }

            if let failure = job.failure {
                Section {
                    Text(verbatim: JobFormat.withoutLeadingSymbol(failure))
                        .copyMenu(failure)   // nhấn giữ để sao chép
                } header: {
                    SectionHeader("Nguyên nhân lỗi")
                }
            }

            // Tóm tắt log bằng mô hình AI chạy trên máy (Bài 24). Mục tự ẩn khi máy không dùng được.
            if job.state == .failed {
                AISummarySection(model: aiSummary, job: job)
            }

            // Job đang chạy: log mới hiện ngay tại đây (Bài 26). Job xong thì mục ẩn đi, Task nghe log
            // của mục bị huỷ theo.
            if job.state == .running {
                LiveLogSection(api: api, jobID: job.id, liveLogs: store?.liveLogs)
            }

            Section {
                // NavigationLink(destination:) đẩy thẳng một View, không cần navigationDestination
                NavigationLink {
                    // Cùng hub với mục "Log trực tiếp": mở màn Log không tạo thêm vòng hỏi máy chủ
                    LogView(api: api, jobID: job.id, runNumber: job.runNumber,
                            isFinished: job.state.isFinished, cache: store?.offlineCache,
                            liveLogs: store?.liveLogs)
                } label: {
                    Label("Xem log", systemImage: "text.alignleft")
                }
                .accessibilityIdentifier(AccessibilityID.openLogButton)
            }

            infoSection

            if !model.sortedParameters.isEmpty {
                Section {
                    ForEach(model.sortedParameters) { parameter in
                        LabeledContent {
                            Text(verbatim: parameter.value.displayText)
                                .foregroundStyle(Color.secondaryText)
                        } label: {
                            Text(verbatim: parameter.id)
                                .font(.body.monospaced())
                        }
                    }
                } header: {
                    SectionHeader("Tham số")
                }
            }

            if let command = job.command {
                Section {
                    Text(verbatim: command)
                        .font(.footnote.monospaced())
                        .copyMenu(command)
                } header: {
                    SectionHeader("Lệnh")
                }
            }
        }
        // Ghi rõ kiểu thẻ bo góc: ở cột phải của split view (iPad, iPhone Duo mở ra) kiểu mặc định là `.grouped`,
        // các dòng trải sát mép cột và đầu trang có đường kẻ trên dưới. Trang chi tiết của app Cài đặt trên iPad
        // dùng thẻ bo góc như trên iPhone. iPhone không đổi gì (mặc định đã là `.insetGrouped`).
        .listStyle(.insetGrouped)
        // Tiêu đề ngắn: thanh điều hướng có nút ở hai bên, tên dài như "Build ứng dụng" bị cắt
        // khi chữ lớn (audit báo "Text clipped"). Tên đầy đủ nằm trong thẻ đầu trang.
        .navigationTitle(shortTitle)
        .hidesTabBarDuringAudit()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { actionsMenu }
        .refreshable { await model.reload() }
        // Theo dõi tới khi job xong. `.task` tự huỷ vòng lặp khi rời màn hình.
        .task { await model.followUntilFinished() }
        // Handoff (Bài 30): đang xem job này thì iPad, Mac cùng Apple ID hiện biểu tượng app CI, chạm vào
        // là mở đúng job. SwiftUI chỉ quảng bá activity của màn đang thấy; rời màn là ngừng. Loại
        // activity phải có trong `NSUserActivityTypes` của Info.plist.
        // `isActive`: app đang bị che bởi màn khoá Face ID thì không quảng bá job đang xem.
        .userActivity(JobHandoff.activityType, isActive: lock?.hidesContent != true) { activity in
            JobActivity.configure(activity, job: job)
        }
        // Người dùng có thể vừa bật Apple Intelligence hay mô hình vừa tải xong: đọc lại mỗi lần hiện
        .onAppear { aiSummary.refreshAvailability() }
        // Job mình vừa bắt đầu chạy xong: rung báo thành công / lỗi (Bài 19). Quy tắc ở FeedbackRules.swift.
        .sensoryFeedback(trigger: job.state) { old, new in
            HapticRules.jobStateChanged(from: old, to: new, isOwnJob: startedHere)?.sensoryFeedback
        }
        .confirmationDialog("Huỷ job này?", isPresented: $confirmingCancel, titleVisibility: .visible) {
            Button("Huỷ job", role: .destructive) {
                Task { await model.perform(.cancel) }
            }
            .accessibilityIdentifier(AccessibilityID.confirmCancelButton)
            Button("Không", role: .cancel) {}
        } message: {
            Text("Job đang chạy sẽ dừng ngay. Các bước đã chạy không được hoàn tác.")
        }
        // Chạy lại thành công → chuyển sang màn chi tiết của job mới
        .navigationDestination(item: $model.retriedJob) { newJob in
            JobDetailView(api: api, job: newJob, startedHere: true)
        }
    }

    /// "#107", hoặc tên job khi máy chủ không trả số lần chạy.
    private var shortTitle: Text {
        if let runNumber = job.runNumber {
            Text(verbatim: "#\(runNumber)")
        } else {
            job.titleText
        }
    }

    // MARK: - Các phần của màn hình

    /// Đầu trang: icon lớn, trạng thái, tên job, số lần chạy, canh giữa và nằm thẳng trên nền (không có
    /// khung thẻ), như đầu trang của Danh bạ hay Sức khoẻ. Màu chữ trạng thái vẫn đạt tương phản trên nền
    /// xám của List (thấp nhất khoảng 4,8:1, xem Tokens.swift).
    private var header: some View {
        Section {
            VStack(spacing: Spacing.xs) {
                Image(systemName: job.state.systemImage)
                    .font(.system(size: min(iconSize, 96)))
                    .foregroundStyle(job.state.color)
                    .contentTransition(motion.symbolTransition)   // icon mới thay icon cũ (Bài 19)
                    .accessibilityHidden(true)   // trạng thái đã có ở dòng chữ bên dưới
                    .padding(.bottom, Spacing.xxs)

                Text(job.state.title)
                    .font(.title2.bold())
                    .foregroundStyle(job.state.color)
                    .contentTransition(motion.textTransition)
                    .accessibilityIdentifier(AccessibilityID.jobState)
                job.titleText
                    .font(.headline)
                if let runNumber = job.runNumber {
                    Text("Lần chạy #\(runNumber)")
                        .foregroundStyle(Color.secondaryText)
                }
                if job.promoted == true {
                    Label("Chạy ngay, không chờ hàng đợi", systemImage: "bolt.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            // Trạng thái đổi khi tải lại: icon, chữ và màu chuyển mượt thay vì nhảy (Bài 19)
            .animation(motion.change, value: job.state)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: Spacing.xs, leading: Spacing.md, bottom: Spacing.xs, trailing: Spacing.md))
        }
    }

    /// Cỡ icon trạng thái ở đầu trang: 56 điểm ở cỡ chữ mặc định, lớn theo Dynamic Type (tối đa 96).
    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 56

    private var motion: MotionLevel { .current(reduceMotion: reduceMotion) }

    private var infoSection: some View {
        Section {
            if let action = job.actionName {
                row("Loại job", value: action, isIdentifier: true)
            }
            if let createdBy = job.createdBy {
                row("Người tạo", value: createdBy, isIdentifier: true)
            }
            if let machine = job.machine {
                row("Máy chạy", value: machine, isIdentifier: true)
            }
            if let createdAt = job.createdAt {
                row("Tạo lúc", value: createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale)))
            }
            if let startedAt = job.startedAt {
                row("Bắt đầu", value: startedAt.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: locale)))
            }
            if let finishedAt = job.finishedAt {
                row("Kết thúc", value: finishedAt.formatted(Date.FormatStyle(date: .omitted, time: .standard, locale: locale)))
            }
            if let duration = job.duration() {
                row("Thời gian chạy", value: JobFormat.duration(duration, locale: locale))
            }
            if let exitCode = job.exitCode {
                row("Mã thoát", value: String(exitCode))
            }
            if job.timedOut == true {
                row("Quá thời gian", value: String(localized: "Có"))
            }
        } header: {
            SectionHeader("Thông tin")
        }
    }

    /// Một dòng "nhãn — giá trị". Nhãn dịch được (`LocalizedStringKey`), giá trị là dữ liệu.
    /// - Parameter isIdentifier: giá trị là mã kỹ thuật ("sam.lee", "xcode.build"):
    ///   cho VoiceOver đọc bản đã thay dấu chấm, gạch bằng khoảng trắng.
    private func row(_ title: LocalizedStringKey, value: String, isIdentifier: Bool = false) -> some View {
        LabeledContent {
            Text(verbatim: value)
                .foregroundStyle(Color.secondaryText)
                .accessibilityLabel(Text(verbatim: isIdentifier ? spokenIdentifier(value) : value))
        } label: {
            Text(title)
        }
    }

    /// Menu "…" ở góc phải với các thao tác hợp lệ theo trạng thái job.
    @ToolbarContentBuilder
    private var actionsMenu: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if model.canPromote {
                    Button("Chạy ngay", systemImage: "bolt") {
                        Task { await model.perform(.promote) }
                    }
                }
                if model.canRetry {
                    Button("Chạy lại", systemImage: "arrow.clockwise") {
                        Task { await model.perform(.retry) }
                    }
                    .accessibilityIdentifier(AccessibilityID.retryButton)
                }
                // Chia sẻ link `ciapp://job/<mã>` (Bài 9, 17). Link chỉ có mã job: không có địa chỉ
                // máy chủ hay API key. Người nhận mở được khi app của họ kết nối cùng máy chủ.
                // Cùng chữ và icon với menu nhấn giữ trên danh sách (JobContextMenu).
                ShareLink(item: DeepLink.job(id: job.id).url) {
                    Label("Chia sẻ link job", systemImage: "square.and.arrow.up")
                }
                // Thao tác phá huỷ nằm CUỐI menu, tách riêng một nhóm, như "Xoá" trong menu của Tệp và
                // Ảnh (Bài 33): ngón tay mở menu ra không chạm nhầm vào nó đầu tiên.
                if model.canCancel {
                    Section {
                        Button("Huỷ job", systemImage: "stop.circle", role: .destructive) {
                            confirmingCancel = true
                        }
                        .accessibilityIdentifier(AccessibilityID.cancelJobButton)
                    }
                }
            } label: {
                // Nhãn luôn là MỘT Label cố định. Nếu đổi qua lại giữa ProgressView và Label, SwiftUI
                // phải nhúng view tuỳ biến vào thanh điều hướng: chữ "Thao tác" vẫn nằm trong cây
                // trợ năng nhưng bị ẩn, và audit báo "Text clipped".
                // iOS 26: "…" không viền, vì nút đã nằm trong khung kính tròn (xem ToolbarSymbol)
                Label("Thao tác", systemImage: ToolbarSymbol.more)
            }
            .disabled(model.runningAction != nil)   // đang chạy thao tác: làm mờ nút, tránh bấm hai lần
            .accessibilityIdentifier(AccessibilityID.jobActionsMenu)
        }
    }
}

private extension View {
    /// Nhấn giữ → menu "Sao chép".
    ///
    /// Không dùng `.textSelection(.enabled)`: mỗi đoạn chữ sẽ thành phần tử tương tác,
    /// và accessibility audit báo "Hit area is too small" / "Text clipped".
    func copyMenu(_ text: String) -> some View {
        contextMenu {
            Button("Sao chép", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = text
            }
        }
    }
}

#Preview {
    NavigationStack {
        JobDetailView(api: DemoCIServer.shared, job: DemoCIServer.sampleJobs(now: .now)[2])
    }
}
