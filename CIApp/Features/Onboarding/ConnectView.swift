import SwiftUI

/// Màn hình đầu tiên: nhập địa chỉ máy chủ CI, hoặc dùng thử với dữ liệu mẫu.
struct ConnectView: View {
    @Environment(ServerStore.self) private var store

    @State private var address = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?
    /// Có giá trị thì hiện hộp thoại "Tin cậy chứng chỉ này?".
    @State private var untrustedFingerprint: String?

    /// Ô địa chỉ có đang được chọn (bàn phím đang mở) không.
    @FocusState private var addressFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Image(systemName: "hammer.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(Color.brand)
                            .accessibilityHidden(true)
                        Text("Theo dõi build, xem log và bắt đầu build mới ngay trên iPhone.")
                            .foregroundStyle(Color.secondaryText)
                    }
                    .padding(.vertical, Spacing.xs)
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
            .navigationTitle("Kết nối máy chủ CI")
            // Hộp thoại hỏi tin cậy chứng chỉ tự ký (giống SSH hỏi lần đầu kết nối)
            .alert(
                "Tin cậy chứng chỉ này?",
                isPresented: Binding(
                    get: { untrustedFingerprint != nil },
                    set: { if !$0 { untrustedFingerprint = nil } }),
                presenting: untrustedFingerprint
            ) { fingerprint in
                Button("Tin cậy và kết nối") { connect(trusting: fingerprint) }
                Button("Huỷ", role: .cancel) {}
            } message: { fingerprint in
                Text("Máy chủ dùng chứng chỉ tự ký. Chỉ tin cậy khi dấu vân tay SHA-256 dưới đây khớp với chứng chỉ của máy chủ:\n\n\(fingerprint)")
            }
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
}
