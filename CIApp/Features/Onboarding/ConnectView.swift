import CIFeatures
import CINetworking
import CIShared
import PhotosUI
import SwiftUI

/// Màn hình đầu tiên: nhập địa chỉ máy chủ CI (gõ tay hoặc quét mã QR), hoặc dùng thử với dữ liệu mẫu.
struct ConnectView: View {
    @Environment(ServerStore.self) private var store
    /// Giữ địa chỉ từ link `ciapp://connect?server=…` (xem `AppRouter.pendingServerAddress`).
    @Environment(AppRouter.self) private var router

    @State private var address = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?
    /// Có giá trị thì hiện hộp thoại "Tin cậy chứng chỉ này?".
    @State private var untrustedFingerprint: String?

    /// Cạnh ô icon ở đầu trang: 64 điểm ở cỡ chữ mặc định, lớn theo Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var heroIconSize: CGFloat = 64

    /// Ô địa chỉ có đang được chọn (bàn phím đang mở) không.
    @FocusState private var addressFocused: Bool

    /// Đang mở camera quét mã QR (sheet).
    @State private var isScanning = false
    /// Ảnh người dùng vừa chọn trong PhotosPicker.
    @State private var photoItem: PhotosPickerItem?
    @State private var isReadingPhoto = false

    var body: some View {
        NavigationStack {
            Form {
                // Đầu trang canh giữa, nằm thẳng trên nền (không khung thẻ), như trang giới thiệu một chức năng
                // trong app Cài đặt: ô icon lớn rồi một câu mô tả.
                Section {
                    VStack(spacing: Spacing.sm) {
                        SettingsIcon(systemImage: "hammer.fill", tile: IconTile.blue, size: min(heroIconSize, 112))
                        Text("Theo dõi build, xem log và bắt đầu build mới ngay trên iPhone.")
                            .foregroundStyle(Color.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }

                Section {
                    TextField("Địa chỉ máy chủ", text: $address, prompt: Text(verbatim: "ci.local"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)   // phím Enter trên bàn phím hiện chữ "Đi"
                        .focused($addressFocused)
                        .onSubmit(startConnecting)
                        .accessibilityIdentifier(AccessibilityID.addressField)

                    Button(action: startConnecting) {
                        HStack {
                            Text("Kết nối")
                            Spacer()
                            if isConnecting { ProgressView() }
                        }
                    }
                    .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || isConnecting)
                    .accessibilityIdentifier(AccessibilityID.connectButton)

                    qrCodeButtons
                } header: {
                    SectionHeader("Máy chủ của bạn")
                } footer: {
                    SectionHeader("Ví dụ: ci.local, 192.168.1.10:8080 hoặc dán link tài liệu …/api/v1/docs. iPhone phải cùng mạng Wi-Fi với máy chủ.", isFooter: true)
                }

                if let errorMessage {
                    Section {
                        Label {
                            Text(verbatim: errorMessage)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Color.warningText)
                        }
                        .accessibilityIdentifier(AccessibilityID.connectError)
                    }
                }

                Section {
                    Button {
                        store.useDemo()
                    } label: {
                        Label("Dùng thử với dữ liệu mẫu", systemImage: "play.rectangle")
                    }
                    .accessibilityIdentifier(AccessibilityID.demoButton)
                } footer: {
                    SectionHeader("Máy chủ giả lập chạy ngay trong app, không cần mạng.", isFooter: true)
                }
            }
            // iPad: nội dung không rộng quá ~700 điểm (Bài 18). iPhone không đổi gì.
            .readableContentWidth()
            .navigationTitle("Kết nối máy chủ CI")
            .sheet(isPresented: $isScanning) { scannerSheet }
            // Ảnh vừa chọn: tìm mã QR trong ảnh
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await readQRCode(from: item) }
            }
            // Link `ciapp://connect?server=…` (mở từ ngoài app, hoặc trước khi màn này hiện ra)
            .onChange(of: router.pendingServerAddress, initial: true) { _, server in
                guard let server else { return }
                router.pendingServerAddress = nil
                useScannedText(server)
            }
            // Hộp thoại hỏi tin cậy chứng chỉ tự ký (giống SSH hỏi lần đầu kết nối)
            .alert(
                "Tin cậy chứng chỉ này?",
                isPresented: Binding(
                    get: { untrustedFingerprint != nil },
                    set: { if !$0 { untrustedFingerprint = nil } }
                ),
                presenting: untrustedFingerprint
            ) { fingerprint in
                Button("Tin cậy và kết nối") { connect(trusting: fingerprint) }
                Button("Huỷ", role: .cancel) {}
            } message: { fingerprint in
                Text("Máy chủ dùng chứng chỉ tự ký. Chỉ tin cậy khi dấu vân tay SHA-256 dưới đây khớp với chứng chỉ của máy chủ:\n\n\(fingerprint)")
            }
        }
    }

    /// "Quét mã QR" (chỉ khi máy có camera hỗ trợ) và "Chọn ảnh có mã QR" (luôn có: Simulator
    /// không có camera, và người dùng có thể đã chụp màn hình mã QR).
    @ViewBuilder
    private var qrCodeButtons: some View {
        if QRScannerView.isAvailable {
            Button {
                isScanning = true
            } label: {
                Label("Quét mã QR", systemImage: "qrcode.viewfinder")
            }
            .accessibilityIdentifier(AccessibilityID.scanQRButton)
        }

        // Closure `label` của PhotosPicker là `@Sendable`: chỉ đặt nội dung cố định trong đó,
        // phần phụ thuộc @State (vòng quay khi đang đọc ảnh) đặt ở `.overlay` bên ngoài.
        PhotosPicker(selection: $photoItem, matching: .images) {
            Label("Chọn ảnh có mã QR", systemImage: "photo.on.rectangle")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .trailing) {
            if isReadingPhoto { ProgressView() }
        }
        .disabled(isReadingPhoto || isConnecting)
        .accessibilityIdentifier(AccessibilityID.pickQRPhotoButton)
    }

    private var scannerSheet: some View {
        NavigationStack {
            QRScannerView(
                onScan: { text in
                    isScanning = false
                    useScannedText(text)
                },
                onFailure: {
                    isScanning = false
                    errorMessage = String(localized: "Không mở được camera.")
                }
            )
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Quét mã QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { isScanning = false }
                }
            }
        }
    }

    /// Điền địa chỉ trong mã QR (hoặc link) vào ô địa chỉ. KHÔNG tự kết nối: người dùng xem lại
    /// địa chỉ rồi tự bấm Kết nối, vì mã QR có thể do người khác dán lên.
    private func useScannedText(_ text: String) {
        do {
            address = try ServerQRCode.serverAddress(from: text)
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    private func readQRCode(from item: PhotosPickerItem) async {
        isReadingPhoto = true
        defer {
            isReadingPhoto = false
            photoItem = nil   // chọn lại đúng ảnh đó lần nữa vẫn được xử lý
        }
        do {
            // Tải dữ liệu ảnh gốc từ Thư viện (có thể phải tải từ iCloud)
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw QRImageReader.ReadError.unreadableImage
            }
            let payloads = try await QRImageReader.readQRCodes(in: data)
            address = try ServerQRCode.serverAddress(fromAnyOf: payloads)
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    private func startConnecting() {
        connect(trusting: nil)
    }

    private func connect(trusting fingerprint: String?) {
        addressFocused = false   // ẩn bàn phím
        isConnecting = true
        errorMessage = nil
        Task {
            defer { isConnecting = false }
            do {
                try await store.connect(to: address, trusting: fingerprint)
                // Thành công: store đổi `connection`, RootView tự chuyển sang các tab
            } catch CIError.untrustedCertificate(let fingerprint) {
                untrustedFingerprint = fingerprint
            } catch {
                errorMessage = describe(error)
            }
        }
    }
}

#Preview {
    ConnectView()
        .environment(ServerStore.forLaunch(arguments: [LaunchArgument.uiTesting]))
        .environment(AppRouter())
}
