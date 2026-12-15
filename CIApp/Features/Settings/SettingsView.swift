import CIFeatures
import CIModels
import CIShared
import SwiftUI
import UIKit

/// Tab "Cài đặt": máy chủ, thông báo, Live Activity, API key, khoá bằng Face ID, chế độ màu, ngôn ngữ,
/// ủng hộ tác giả, dữ liệu offline, báo cáo lỗi, thông tin phiên bản.
struct SettingsView: View {
    @Environment(ServerStore.self) private var store
    @Environment(TipStore.self) private var tips

    /// Đọc và ghi lựa chọn chế độ màu trong UserDefaults. `RootView` cũng đọc cùng khoá này,
    /// nên đổi ở đây thì cả app đổi màu ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Hàm mở một URL (trang web, hoặc trang Cài đặt của iOS), do hệ thống cung cấp.
    @Environment(\.openURL) private var openURL

    /// Chữ trong ô API key. Chỉ nằm trong bộ nhớ, bấm "Lưu" mới ghi vào Keychain.
    @State private var newAPIKey = ""
    @State private var keyError: String?
    @State private var confirmingDisconnect = false

    /// Công tắc "Báo khi job xong". RootView đọc cùng khoá để bật/tắt vòng theo dõi job.
    @AppStorage(JobNotifier.enabledKey) private var notifiesWhenFinished = false
    /// Người dùng đã từ chối quyền thông báo (hộp thoại của iOS, hoặc tắt trong Cài đặt của iPhone).
    @State private var notificationsDenied = false

    /// Công tắc "Live Activity khi build". BuildView (bắt đầu) và RootView (cập nhật) đọc cùng khoá,
    /// cùng `UserDefaults.standard` (không truyền `store:`), như công tắc thông báo.
    @AppStorage(BuildActivityAttributes.enabledKey) private var showsLiveActivity = false
    /// Live Activity của app bị tắt trong Cài đặt của iPhone.
    @State private var liveActivitiesDisabled = false

    /// Khoá app bằng Face ID: xác thực khi bật công tắc (xem `lockSection`).
    @Environment(AppLock.self) private var lock
    /// Công tắc "Khoá bằng Face ID". `AppLock` đọc cùng khoá mỗi khi app vào nền.
    @AppStorage(AppLock.enabledKey) private var locksWithFaceID = false
    /// iPhone chưa đặt mật mã: không khoá được, công tắc bị tắt lại.
    @State private var lockUnavailable = false
    /// Xác thực lúc bật công tắc không thành công (sai, hoặc bấm Huỷ).
    @State private var lockConfirmFailed = false

    /// Job và log đã lưu để xem offline (Bài 15). Đọc lại mỗi lần mở tab và sau khi xoá.
    @State private var offlineUsage = OfflineUsage()

    /// Công tắc "Gửi báo cáo lỗi ẩn danh" (Bài 20). Firebase đọc cùng khoá (`TelemetryConsent`).
    @AppStorage(TelemetryConsent.enabledKey) private var sendsReports = TelemetryConsent.defaultValue
    /// Analytics và Crashlytics: bật/tắt thu thập khi đổi công tắc.
    @Environment(\.telemetry) private var telemetry

    var body: some View {
        NavigationStack {
            Form {
                serverSection
                notificationSection
                liveActivitySection
                apiKeySection
                lockSection

                Section {
                    // Như app Cài đặt (Màn hình & Độ sáng): một dòng ghi lựa chọn hiện tại, chạm vào thì mở
                    // trang chọn riêng. Trước đây Picker dạng .inline nằm ngay đây, tên "Chế độ màu" thành một
                    // dòng chữ trơ trọi không chạm được phía trên ba lựa chọn.
                    NavigationLink {
                        appearancePage
                    } label: {
                        LabeledContent {
                            Text(appearance.title)
                                .foregroundStyle(Color.secondaryText)
                        } label: {
                            SettingsLabel("Chế độ màu", systemImage: "circle.lefthalf.filled", tile: IconTile.blue)
                        }
                    }

                    // iOS có sẵn trang chọn ngôn ngữ RIÊNG cho từng app (Cài đặt → CI → Ngôn ngữ).
                    Button {
                        openURL(URL(string: UIApplication.openSettingsURLString)!)
                    } label: {
                        LabeledContent {
                            Text(currentLanguageName)
                                .foregroundStyle(Color.secondaryText)
                        } label: {
                            SettingsLabel("Ngôn ngữ", systemImage: "globe", tile: IconTile.blue)
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityHint("Mở Cài đặt của iPhone để đổi ngôn ngữ cho app")
                } header: {
                    SectionHeader("Giao diện")
                }

                TipSection()

                offlineSection

                reportSection

                Section {
                    LabeledContent {
                        Text(AppInfo.versionString())
                            .foregroundStyle(Color.secondaryText)
                    } label: {
                        SettingsLabel("Phiên bản", systemImage: "info", tile: IconTile.gray)
                    }
                    externalLink("Mã nguồn trên GitHub", systemImage: "chevron.left.forwardslash.chevron.right",
                                 tile: IconTile.gray, destination: AppConfig.sourceCodeURL)
                    externalLink("Chính sách quyền riêng tư", systemImage: "hand.raised.fill",
                                 tile: IconTile.blue, destination: AppConfig.privacyPolicyURL)
                } header: {
                    SectionHeader("Thông tin")
                }
            }
            // iPad: nội dung không rộng quá ~700 điểm (Bài 18). iPhone không đổi gì.
            .readableContentWidth()
            .navigationTitle("Cài đặt")
            .hidesTabBarDuringAudit()
            // Tải các gói ủng hộ mỗi lần mở tab (đã tải được thì TipStore bỏ qua)
            .task { await tips.loadProducts() }
            // Đọc lại dung lượng offline mỗi lần mở tab: tab Job vừa lưu thêm job, log. Đặt ở Form chứ
            // không ở Section: Form chỉ tạo các dòng sắp hiện lên, mục này nằm cuối nên tạo muộn.
            .task { refreshOfflineUsage() }
            .confirmationDialog("Ngắt kết nối máy chủ?", isPresented: $confirmingDisconnect,
                                titleVisibility: .visible) {
                Button("Ngắt kết nối", role: .destructive) { store.disconnect() }
                    .accessibilityIdentifier(AccessibilityID.confirmDisconnectButton)
            } message: {
                Text("API key vẫn được giữ trong Keychain cho lần kết nối sau.")
            }
        }
    }

    // MARK: - Máy chủ

    private var serverSection: some View {
        Section {
            LabeledContent {
                Group {
                    if let url = store.serverURL {
                        Text(verbatim: url.absoluteString)
                    } else {
                        Text("Máy chủ giả lập (demo)")
                    }
                }
                .foregroundStyle(Color.secondaryText)
                .multilineTextAlignment(.trailing)
            } label: {
                SettingsLabel("Địa chỉ", systemImage: "server.rack", tile: IconTile.gray)
            }

            if let fingerprint = store.pinnedFingerprint {
                // Hiện 4 cặp đầu và cuối, đủ để so với máy chủ mà không chiếm chỗ
                LabeledContent {
                    Text(verbatim: Self.shortFingerprint(fingerprint))
                        .font(.footnote.monospaced())
                        .foregroundStyle(Color.secondaryText)
                } label: {
                    SettingsLabel("Chứng chỉ tin cậy", systemImage: "checkmark.shield.fill", tile: IconTile.green)
                }
            }

            Button("Ngắt kết nối", role: .destructive) { confirmingDisconnect = true }
                .foregroundStyle(Color.dangerText)
                .accessibilityIdentifier(AccessibilityID.disconnectButton)
        } header: {
            SectionHeader("Máy chủ")
        }
    }

    static func shortFingerprint(_ fingerprint: String) -> String {
        let parts = fingerprint.split(separator: ":")
        guard parts.count > 8 else { return fingerprint }
        return parts.prefix(4).joined(separator: ":") + " … " + parts.suffix(4).joined(separator: ":")
    }

    // MARK: - Thông báo

    private var notificationSection: some View {
        Section {
            Toggle(isOn: $notifiesWhenFinished) {
                SettingsLabel("Báo khi job xong", systemImage: "bell.badge.fill", tile: IconTile.red)
            }
                .accessibilityIdentifier(AccessibilityID.notificationsToggle)
            if notificationsDenied {
                // Mở thẳng trang Thông báo của app trong Cài đặt của iPhone
                Button("Mở Cài đặt") {
                    openURL(URL(string: UIApplication.openNotificationSettingsURLString)!)
                }
            }
        } header: {
            SectionHeader("Thông báo")
        } footer: {
            if notificationsDenied {
                SectionHeader("Thông báo của app đang bị tắt trong Cài đặt của iPhone.", isFooter: true)
            } else {
                SectionHeader("Khi app đang mở, app hỏi máy chủ mỗi 5 giây. Muốn được báo cả khi app đã đóng, máy chủ cần gửi push.", isFooter: true)
            }
        }
        // Vừa bật công tắc: xin quyền. Bị từ chối thì tắt lại và chỉ đường vào Cài đặt của iPhone.
        .onChange(of: notifiesWhenFinished) { _, isOn in
            guard isOn else { return }
            Task {
                let granted = await JobNotifier().requestAuthorization()
                notificationsDenied = !granted
                if !granted { notifiesWhenFinished = false }
            }
        }
        // Mở tab Cài đặt: kiểm tra lại, phòng khi người dùng đã tắt thông báo trong Cài đặt của iPhone
        .task {
            if notifiesWhenFinished {
                notificationsDenied = await !JobNotifier().isAuthorized()
            }
        }
    }

    // MARK: - Khoá bằng Face ID

    private var lockSection: some View {
        Section {
            Toggle(isOn: $locksWithFaceID) {
                SettingsLabel("Khoá bằng Face ID", systemImage: "faceid", tile: IconTile.green)
            }
                .accessibilityIdentifier(AccessibilityID.appLockToggle)
        } header: {
            SectionHeader("Bảo mật")
        } footer: {
            if lockUnavailable {
                SectionHeader("iPhone chưa đặt mật mã nên chưa khoá được app. Hãy đặt mật mã trong Cài đặt của iPhone.", isFooter: true)
            } else if lockConfirmFailed {
                SectionHeader("Chưa xác thực được nên chưa bật khoá.", isFooter: true)
                    .accessibilityIdentifier(AccessibilityID.appLockFailed)
            } else {
                SectionHeader("Rời app thì nội dung được che lại. Mở lại app cần Face ID hoặc mật mã của iPhone.", isFooter: true)
            }
        }
        // Vừa bật công tắc: xác thực một lần để xác nhận. Không thành công thì tắt lại, để không
        // bật một chức năng khoá mà chính người bật cũng không mở được.
        .onChange(of: locksWithFaceID) { _, isOn in
            guard isOn else { return }
            Task {
                let result = await lock.confirmEnabling()
                lockUnavailable = result == .unavailable
                lockConfirmFailed = result == .failure
                if result != .success { locksWithFaceID = false }
            }
        }
    }

    // MARK: - API key

    private var apiKeySection: some View {
        Section {
            if store.hasAPIKey {
                LabeledContent {
                    // HStack chứ không `Label`: xem ServiceRow (StatusView.swift), dòng cao bất thường trên iPad
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "lock.fill")
                            .accessibilityHidden(true)
                        Text("Đã lưu")
                    }
                    .foregroundStyle(Color.successText)
                } label: {
                    SettingsLabel("API key", systemImage: "key.fill", tile: IconTile.gray)
                }
                .accessibilityIdentifier(AccessibilityID.apiKeySaved)
                Button("Xoá API key", role: .destructive) { store.deleteAPIKey() }
                    .foregroundStyle(Color.dangerText)
                    .accessibilityIdentifier(AccessibilityID.deleteAPIKeyButton)
            } else {
                // SecureField: ô nhập ẩn ký tự (••••), không gợi ý, không lưu vào bàn phím.
                // Không đặt `.textContentType(.password)`: key không phải mật khẩu đăng nhập,
                // gắn vào thì bàn phím hiện thanh gợi ý mật khẩu không liên quan.
                // Phím Return thành "Xong" và lưu luôn, không cần chạm nút bên dưới.
                SecureField("API key", text: $newAPIKey, prompt: Text("Dán API key"))
                    .submitLabel(.done)
                    .onSubmit { if canSaveKey { saveKey() } }
                    .accessibilityIdentifier(AccessibilityID.apiKeyField)
                // Nút chỉ hiện khi đã có chữ: nút bị mờ trong Form có màu y như chữ gợi ý "Dán API key",
                // trông như hai dòng gợi ý chồng nhau.
                if canSaveKey {
                    Button("Lưu vào Keychain", action: saveKey)
                        .accessibilityIdentifier(AccessibilityID.saveAPIKeyButton)
                }
            }
            if let keyError {
                Text(verbatim: keyError)
                    .foregroundStyle(Color.dangerText)
            }
        } header: {
            SectionHeader("API key")
        } footer: {
            SectionHeader("Cần để bắt đầu build, huỷ hoặc chạy lại job. Xem job và log thì không cần. Key được mã hoá trong Keychain và chỉ nằm trên iPhone này.", isFooter: true)
        }
    }

    private var canSaveKey: Bool {
        !newAPIKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func saveKey() {
        do {
            try store.saveAPIKey(newAPIKey)
            newAPIKey = ""
            keyError = nil
        } catch {
            keyError = String(localized: "Không lưu được vào Keychain.")
        }
    }

    // MARK: - Ngôn ngữ

    /// Tên ngôn ngữ app đang dùng, viết bằng chính ngôn ngữ đó: "Tiếng Việt", "English".
    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "vi"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.capitalized(with: Locale(identifier: code))
    }
}

// Hai mục thêm sau (Bài 14, Bài 15) nằm trong extension để thân struct không quá dài (SwiftLint
// `type_body_length`). Cùng file nên vẫn đọc được các thuộc tính `private` ở trên.
extension SettingsView {
    // MARK: - Live Activity

    private var liveActivitySection: some View {
        Section {
            Toggle(isOn: $showsLiveActivity) {
                SettingsLabel("Live Activity khi build", systemImage: "timer", tile: IconTile.orange)
            }
                .accessibilityIdentifier(AccessibilityID.liveActivityToggle)
            if liveActivitiesDisabled {
                Button("Mở Cài đặt") {
                    openURL(URL(string: UIApplication.openSettingsURLString)!)
                }
            }
        } header: {
            SectionHeader("Live Activity")
        } footer: {
            if liveActivitiesDisabled {
                SectionHeader("Live Activity của app đang bị tắt trong Cài đặt của iPhone.", isFooter: true)
            } else {
                SectionHeader("Bắt đầu build thì màn hình khoá và Dynamic Island hiện trạng thái và thời gian chạy của job. App chỉ cập nhật được khi đang mở.", isFooter: true)
            }
        }
        // Live Activity không cần hỏi quyền như thông báo, nhưng người dùng có thể đã tắt nó cho app
        // trong Cài đặt của iPhone. Khi đó tắt lại công tắc và chỉ đường vào Cài đặt.
        .onChange(of: showsLiveActivity) { _, isOn in
            if isOn {
                liveActivitiesDisabled = !LiveBuildActivities.areEnabled
                if liveActivitiesDisabled { showsLiveActivity = false }
            } else {
                // Tắt công tắc: gỡ luôn các Live Activity đang hiện, vì app sẽ không cập nhật chúng nữa
                Task { await LiveBuildActivities().endAll() }
            }
        }
        .task {
            if showsLiveActivity {
                liveActivitiesDisabled = !LiveBuildActivities.areEnabled
            }
        }
    }

    // MARK: - Dữ liệu offline

    private var offlineSection: some View {
        Section {
            // `.combine`: VoiceOver đọc "Job đã lưu, 30" một lần; UI test đọc con số từ phần tử này
            LabeledContent("Job đã lưu") {
                Text(offlineUsage.jobCount, format: .number)
                    .foregroundStyle(Color.secondaryText)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.offlineJobCount)

            LabeledContent("Log đã lưu") {
                Text(offlineUsage.logCount, format: .number)
                    .foregroundStyle(Color.secondaryText)
            }

            LabeledContent("Dung lượng") {
                // .byteCount: "12 KB", theo ngôn ngữ của máy
                Text(Int64(offlineUsage.bytes), format: .byteCount(style: .file))
                    .foregroundStyle(Color.secondaryText)
            }

            Button("Xoá dữ liệu đã lưu", role: .destructive) {
                store.offlineCache?.removeAll()
                refreshOfflineUsage()
            }
            .foregroundStyle(Color.dangerText)
            .accessibilityIdentifier(AccessibilityID.clearOfflineDataButton)
        } header: {
            SectionHeader("Dữ liệu offline")
        } footer: {
            SectionHeader("Lưu danh sách job và log của \(OfflineCachePolicy.maxLogs) job xem gần nhất để xem khi mất mạng. Đổi máy chủ hay ngắt kết nối thì dữ liệu cũ bị xoá.", isFooter: true)
        }
    }

    // MARK: - Chế độ màu, link ra ngoài

    /// Trang chọn chế độ màu: mỗi lựa chọn một dòng, dấu ✓ ở dòng đang chọn (như app Cài đặt).
    private var appearancePage: some View {
        Form {
            // `.labelsHidden()`: tên "Chế độ màu" đã là tiêu đề trang, không lặp lại thành một dòng
            Picker("Chế độ màu", selection: $appearance) {
                ForEach(AppAppearance.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .readableContentWidth()
        .navigationTitle("Chế độ màu")
        .navigationBarTitleDisplayMode(.inline)
        .hidesTabBarDuringAudit()
    }

    /// Dòng mở một trang web: ô icon, chữ màu thường và mũi tên ↗ ở cuối dòng như các dòng mở ra ngoài
    /// của app Cài đặt (thay cho chữ xanh của `Link` mặc định).
    private func externalLink(_ title: LocalizedStringKey, systemImage: String, tile: Color,
                              destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                SettingsLabel(title, systemImage: systemImage, tile: tile)
                Spacer()
                Image(systemName: "arrow.up.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.secondaryText)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.primary)
    }

    private func refreshOfflineUsage() {
        offlineUsage = store.offlineCache?.usage() ?? OfflineUsage()
    }

    // MARK: - Báo cáo lỗi (Bài 20)

    private var reportSection: some View {
        Section {
            Toggle(isOn: $sendsReports) {
                SettingsLabel("Gửi báo cáo lỗi ẩn danh", systemImage: "chart.bar.fill", tile: IconTile.purple)
            }
                .accessibilityIdentifier(AccessibilityID.crashReportsToggle)
        } header: {
            SectionHeader("Báo cáo lỗi")
        } footer: {
            Group {
                if telemetry.isFirebaseEnabled {
                    SectionHeader("Gửi báo cáo khi app bị lỗi và số lần dùng các chức năng (mở tab, bắt đầu build) lên Firebase. Không gửi địa chỉ máy chủ, API key, tên job hay log.", isFooter: true)
                } else {
                    SectionHeader("Bản app này không bật Firebase nên không gửi gì.", isFooter: true)
                }
            }
            .accessibilityIdentifier(AccessibilityID.crashReportsFooter)
        }
        // Có hiệu lực ngay với Analytics. Crashlytics ngừng gửi ngay, và từ lần mở app sau thì
        // không ghi crash nữa (xem FirebaseCrashReporter).
        .onChange(of: sendsReports) { _, isOn in
            telemetry.setCollectionEnabled(isOn)
        }
    }
}

#Preview {
    SettingsView()
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting, LaunchArgument.demo]))
        .environment(AppLock(authenticator: FakeAuthenticator(.match)) { false })
        .environment(TipStore())
}
