import CIFeatures
import CIModels
import CIShared
import SwiftUI
import UIKit

// Các mục của tab Cài đặt tách khỏi SettingsView.swift: mỗi mục một View tự giữ trạng thái của nó, để
// SettingsView không vượt 400 dòng (SwiftLint `file_length`) và mỗi mục đọc được riêng.

// MARK: - API key

/// Mục "API key": ô dán key khi chưa có, "Đã lưu" và nút xoá khi đã có (Bài 8, Bài 33).
struct APIKeySection: View {
    @Environment(ServerStore.self) private var store

    /// Chữ trong ô API key. Chỉ nằm trong bộ nhớ, bấm "Lưu" mới ghi vào Keychain.
    @State private var newAPIKey = ""
    @State private var keyError: String?

    var body: some View {
        Section {
            if store.hasAPIKey {
                LabeledContent {
                    HStack(spacing: Spacing.xs) {   // không `Label`: xem ServiceRow (StatusView.swift)
                        Image(systemName: "lock.fill").accessibilityHidden(true)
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
                Text(verbatim: keyError).foregroundStyle(Color.dangerText)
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
}

// MARK: - Giao diện

/// Mục "Giao diện": chế độ màu và ngôn ngữ của app.
struct AppearanceSection: View {
    /// Đọc và ghi lựa chọn chế độ màu trong UserDefaults. `RootView` cũng đọc cùng khoá này,
    /// nên đổi ở đây thì cả app đổi màu ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    /// Hàm mở một URL (trang web, hoặc trang Cài đặt của iOS), do hệ thống cung cấp.
    @Environment(\.openURL) private var openURL

    var body: some View {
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
    }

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

    /// Tên ngôn ngữ app đang dùng, viết bằng chính ngôn ngữ đó: "Tiếng Việt", "English".
    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "vi"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.capitalized(with: Locale(identifier: code))
    }
}

// MARK: - Link ra ngoài

/// Dòng mở một trang web: ô icon, chữ màu thường và mũi tên ↗ ở cuối dòng như các dòng mở ra ngoài
/// của app Cài đặt (thay cho chữ xanh của `Link` mặc định).
struct ExternalLinkRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let tile: Color
    let destination: URL

    init(_ title: LocalizedStringKey, systemImage: String, tile: Color, destination: URL) {
        self.title = title
        self.systemImage = systemImage
        self.tile = tile
        self.destination = destination
    }

    var body: some View {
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
}
