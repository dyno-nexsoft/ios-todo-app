import CIFeatures
import CIModels
import CINetworking
import CIShared
import SwiftUI

/// Tab "Build": form bắt đầu build, các ô nhập dựng tự động từ tài liệu API của máy chủ.
struct BuildView: View {
    @Environment(ServerStore.self) private var store
    @State private var model: BuildViewModel
    @Binding var selectedTab: AppTab
    /// Công tắc "Live Activity khi build" trong Cài đặt (cùng khoá, cùng `UserDefaults.standard`).
    @AppStorage(BuildActivityAttributes.enabledKey) private var showsLiveActivity = false
    /// Ô nhập đang có bàn phím (id tham số); `nil` = bàn phím đóng. Nút "Xong" trên bàn phím gán `nil`.
    @FocusState private var focusedField: String?
    /// Hộp hỏi lại trước khi "Đặt lại" xoá các ô đã sửa (Bài 33).
    @State private var confirmingReset = false
    private let api: any CIAPI

    init(api: any CIAPI, selectedTab: Binding<AppTab>, telemetry: Telemetry = .disabled) {
        self.api = api
        _selectedTab = selectedTab
        _model = State(initialValue: BuildViewModel(api: api, telemetry: telemetry))
    }

    var body: some View {
        NavigationStack {
            Form {
                if !store.hasAPIKey, store.connection != .demo {
                    apiKeyNotice
                }

                if let message = model.errorMessage {
                    Section {
                        if model.fields.isEmpty {
                            // Chưa tải được form: cho nút thử lại
                            ErrorRow(message: message) {
                                Task { await model.loadForm() }
                            }
                        } else {
                            ErrorRow(message: message)
                        }
                    }
                }

                if !model.requiredFields.isEmpty {
                    Section {
                        ForEach(model.requiredFields) { field in
                            FormFieldRow(field: field, values: $model.values, focus: $focusedField,
                                         nextField: nextTypedField(after: field))
                        }
                    } header: {
                        SectionHeader("Mã nguồn")
                    }
                }

                if !model.optionalFields.isEmpty {
                    Section {
                        ForEach(model.optionalFields) { field in
                            FormFieldRow(field: field, values: $model.values, focus: $focusedField,
                                         nextField: nextTypedField(after: field))
                        }
                    } header: {
                        SectionHeader("Tuỳ chọn")
                    } footer: {
                        SectionHeader("Ô để trống sẽ dùng giá trị mặc định của máy chủ.", isFooter: true)
                    }
                }
            }
            // Cuộn form thì bàn phím trượt xuống theo ngón tay, như Tin nhắn và Mail.
            .scrollDismissesKeyboard(.interactively)
            // iPad: nội dung không rộng quá ~700 điểm (Bài 18). iPhone không đổi gì.
            .readableContentWidth()
            .overlay {
                if model.isLoadingForm {
                    ProgressView("Đang tải form…")
                }
            }
            .navigationTitle("Build mới")
            .hidesTabBarDuringAudit()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // Chưa sửa gì thì không có gì để đặt lại: nút mờ. Có sửa thì hỏi lại, vì xoá rồi
                    // không hoàn tác được (Bài 33). Hộp hỏi gắn vào chính nút: trên iPad nó mọc ra từ nút.
                    Button("Đặt lại") { confirmingReset = true }
                        .disabled(!model.hasChanges || model.isSubmitting)
                        .confirmationDialog("Đặt lại form?", isPresented: $confirmingReset, titleVisibility: .visible) {
                            Button("Đặt lại", role: .destructive) { model.reset() }
                            Button("Không", role: .cancel) {}
                        } message: {
                            Text("Các ô bạn đã sửa sẽ về giá trị mặc định.")
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    buildButton
                }
                // Thanh phía trên bàn phím: "Xong" đóng bàn phím. Bắt buộc phải có cho ô số (build_number):
                // bàn phím số không có phím Return, trước đây chỉ còn cách chạm sang ô chữ khác rồi bấm Return.
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Xong") { focusedField = nil }
                        .accessibilityIdentifier(AccessibilityID.keyboardDoneButton)
                }
            }
            .navigationDestination(item: $model.createdJob) { job in
                // `startedHere`: job của mình, rung khi nó chạy xong (Bài 19)
                JobDetailView(api: api, job: job, startedHere: true)
            }
            // Vừa tạo job: bắt đầu Live Activity cho nó (app đang trên màn hình, iOS cho phép).
            // RootView cập nhật nó sau đó. `createdJob` về nil khi quay lại form thì bỏ qua.
            .onChange(of: model.createdJob) { _, job in
                guard let job, showsLiveActivity else { return }
                LiveBuildActivities.start(for: job)
            }
            .task { await model.loadForm() }
        }
    }

    /// Nút "Build". Đang gửi yêu cầu thì thay bằng icon máy bay giấy nhấp nháy (Bài 19).
    ///
    /// Giữ cấu trúc cũ (`if` ở ngoài, `Button("Build")` chữ đơn giản ở trong), KHÔNG đặt `if` bên trong
    /// nhãn của Button: nhãn không còn là chữ đơn giản thì SwiftUI phải nhúng view tuỳ biến vào thanh
    /// điều hướng, và audit dễ báo "Text clipped" (xem chú thích nút Thao tác ở JobDetailView).
    /// `.pulse` chỉ đổi độ mờ, không di chuyển, nên giữ cả khi bật Giảm chuyển động;
    /// chỉ tắt trong UI test không xin hiệu ứng.
    @ViewBuilder
    private var buildButton: some View {
        if model.isSubmitting {
            Image(systemName: "paperplane.fill")
                .foregroundStyle(.tint)
                .symbolEffect(.pulse, options: .repeating, isActive: motion != .off)
                .accessibilityLabel(Text("Đang gửi"))
        } else {
            Button("Build") {
                Task { await model.submit() }
            }
            .prominentToolbarButton()
            .disabled(!model.canSubmit)
            .accessibilityIdentifier(AccessibilityID.startBuildButton)
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var motion: MotionLevel { .current(reduceMotion: reduceMotion) }

    /// Ô gõ phím (chữ, số, danh sách) nằm sau `field` trên màn hình: Return chuyển bàn phím sang ô đó.
    /// `nil` khi `field` là ô gõ phím cuối cùng: Return đóng bàn phím.
    private func nextTypedField(after field: FormField) -> String? {
        let typed = (model.requiredFields + model.optionalFields).filter(\.usesKeyboard)
        guard let index = typed.firstIndex(where: { $0.id == field.id }), index + 1 < typed.count else { return nil }
        return typed[index + 1].id
    }

    /// Nhắc nhập API key: xem job thì không cần, nhưng bắt đầu build thì cần.
    private var apiKeyNotice: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Cần API key")
                        .font(.headline)
                    Text("Bắt đầu build cần API key. Nhập API key trong tab Cài đặt.")
                        .foregroundStyle(Color.secondaryText)
                }
            } icon: {
                // Ô icon kiểu app Cài đặt, cùng icon với dòng API key trong tab Cài đặt
                SettingsIcon(systemImage: "key.fill", tile: IconTile.orange)
            }
            Button("Mở Cài đặt") { selectedTab = .settings }
        }
    }
}

extension FormField {
    /// Ô nhập bằng bàn phím (chữ, số, danh sách), khác công tắc và menu chọn.
    var usesKeyboard: Bool {
        switch kind {
        case .text, .integer, .list: true
        case .boolean, .choice: false
        }
    }
}

/// Một ô nhập, kiểu ô tuỳ theo loại tham số trong tài liệu API.
struct FormFieldRow: View {
    let field: FormField
    @Binding var values: BuildFormValues
    /// Ô đang có bàn phím, của cả form (`BuildView.focusedField`).
    var focus: FocusState<String?>.Binding
    /// Ô gõ phím kế tiếp; `nil` = ô cuối, phím Return thành "Xong" và đóng bàn phím.
    var nextField: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            control
            if let summary = field.summary {
                // Mô tả lấy từ máy chủ (tiếng Anh), là dữ liệu nên không dịch
                Text(verbatim: summary)
                    .font(.footnote)
                    .foregroundStyle(Color.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var control: some View {
        switch field.kind {
        case .boolean:
            Toggle(isOn: flagBinding) { title }
                .accessibilityIdentifier(AccessibilityID.field(field.id))
        case .choice(let options):
            // Menu chứa Picker thay vì Picker dạng menu mặc định: giá trị đang chọn của Picker
            // mặc định có màu xám hệ thống quá nhạt (audit báo "Contrast failed").
            // Tự vẽ nhãn thì chọn được màu từ Design System.
            Menu {
                Picker(selection: textBinding) {
                    if !field.isRequired, field.initialValue == nil {
                        Text("Mặc định").tag("")
                    }
                    ForEach(options, id: \.self) { option in
                        Text(verbatim: option).tag(option)
                    }
                } label: {
                    title
                }
            } label: {
                LabeledContent {
                    HStack(spacing: Spacing.xxs) {
                        choiceText
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.footnote)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Color.secondaryText)
                } label: {
                    title
                }
                .foregroundStyle(Color.primary)   // nhãn của Menu mặc định có màu nhấn (xanh)
            }
            .accessibilityIdentifier(AccessibilityID.field(field.id))
        case .text, .integer, .list:
            // LabeledContent: tên tham số bên trái, ô nhập bên phải
            LabeledContent {
                TextField(text: textBinding, prompt: prompt) { title }
                    .multilineTextAlignment(.trailing)
                    // Tên nhánh, mã commit phải giữ nguyên: tắt tự viết hoa và tự sửa chữ
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(field.kind == .integer ? .numberPad : .default)
                    // Return chuyển sang ô kế tiếp như form của app Danh bạ; ô cuối thì đóng bàn phím
                    .focused(focus, equals: field.id)
                    .submitLabel(nextField == nil ? .done : .next)
                    .onSubmit { focus.wrappedValue = nextField }
                    .accessibilityIdentifier(AccessibilityID.field(field.id))
            } label: {
                title
            }
        }
    }

    /// Giá trị đang chọn; ô trống nghĩa là "Mặc định" (máy chủ tự chọn).
    private var choiceText: Text {
        let value = values.text[field.id, default: ""]
        return value.isEmpty ? Text("Mặc định") : Text(verbatim: value)
    }

    private var title: some View {
        Text(verbatim: field.id)
            .font(.body.monospaced())
    }

    /// Chữ mờ gợi ý trong ô trống.
    /// Chú ý: viết `cond ? Text("A") : Text("B")`, KHÔNG viết `Text(cond ? "A" : "B")`:
    /// cách sau biến chữ thành `String` thường và sẽ không được dịch.
    private var prompt: Text {
        let text = switch field.kind {
        case .list: Text("Cách nhau bằng dấu phẩy")
        // Ô số không gợi ý "0": để trống thì app không gửi và máy chủ tự chọn (máy chủ thật mặc định
        // build_number theo giờ trong ngày), hiện "0" làm người dùng tưởng sẽ gửi số 0.
        default: field.isRequired ? Text("Bắt buộc") : Text("Không bắt buộc")
        }
        // Màu chữ gợi ý mặc định của iOS rất nhạt (dưới chuẩn tương phản): dùng token của Design System
        return text.foregroundStyle(Color.secondaryText)
    }

    /// Binding tới đúng một ô trong `values.text`.
    /// `Binding(get:set:)`: tự định nghĩa cách đọc và ghi giá trị.
    private var textBinding: Binding<String> {
        Binding(
            get: { values.text[field.id, default: ""] },
            set: { values.text[field.id] = $0 }
        )
    }

    private var flagBinding: Binding<Bool> {
        Binding(
            get: { values.flags[field.id, default: false] },
            set: { values.flags[field.id] = $0 }
        )
    }
}

#Preview {
    BuildView(api: DemoCIServer.shared, selectedTab: .constant(.build))
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
}
