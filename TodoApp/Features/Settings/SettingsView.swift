import SwiftData
import SwiftUI
import UIKit

/// Tab "Cài đặt": chế độ màu, ngôn ngữ, xoá việc đã xong, thông tin phiên bản.
struct SettingsView: View {
    /// Đọc và ghi lựa chọn chế độ màu trong UserDefaults. `RootView` cũng đọc cùng khoá này,
    /// nên đổi ở đây thì cả app đổi màu ngay.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    @Environment(\.modelContext) private var context

    /// Hàm mở một URL (trang web, hoặc trang Cài đặt của iOS), do hệ thống cung cấp.
    @Environment(\.openURL) private var openURL

    /// Chỉ lấy các việc đã xong. `#Predicate` được dịch thành truy vấn database,
    /// nên SwiftData lọc ngay trong database thay vì tải hết lên rồi mới lọc.
    @Query(filter: #Predicate<TodoItem> { $0.done == true }) private var doneTodos: [TodoItem]

    /// `true` thì hiện hộp thoại xác nhận xoá.
    @State private var confirmingClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // Picker dạng .inline: mỗi lựa chọn là một dòng, có dấu ✓ ở dòng đang chọn.
                    // Dạng menu mặc định bị cắt chữ khi người dùng bật cỡ chữ lớn (audit báo "Text clipped").
                    Picker("Chế độ màu", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.inline)

                    // iOS có sẵn trang chọn ngôn ngữ RIÊNG cho từng app (Cài đặt → Todo → Ngôn ngữ),
                    // tự xuất hiện khi app có từ 2 ngôn ngữ trở lên. Nút này mở thẳng trang đó.
                    Button {
                        openURL(URL(string: UIApplication.openSettingsURLString)!)
                    } label: {
                        LabeledContent("Ngôn ngữ") {
                            Text(currentLanguageName)
                                .foregroundStyle(Color.secondaryText)   // đủ tương phản hơn màu mặc định
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityHint("Mở Cài đặt của iPhone để đổi ngôn ngữ cho app")
                } header: {
                    // SectionHeader (Design System): đủ tương phản, xem Tokens.swift → secondaryText
                    SectionHeader("Giao diện")
                }

                Section {
                    // role: .destructive → chữ màu đỏ, báo hiệu đây là thao tác nguy hiểm.
                    Button("Xoá \(doneTodos.count) việc đã xong", role: .destructive) {
                        confirmingClear = true
                    }
                    // Đỏ hệ thống hơi nhạt khi làm chữ trên nền trắng: dùng token đủ tương phản
                    .foregroundStyle(Color.dangerText)
                    .disabled(doneTodos.isEmpty)   // không có gì để xoá thì làm mờ nút
                    .accessibilityIdentifier("clearDoneButton")
                } header: {
                    SectionHeader("Dữ liệu")
                } footer: {
                    // footer: dòng chú thích nhỏ phía dưới Section
                    SectionHeader("Thao tác này không hoàn tác được.", isFooter: true)
                }

                Section {
                    // LabeledContent: nhãn bên trái, giá trị bên phải (giống app Cài đặt).
                    LabeledContent("Phiên bản") {
                        Text(AppInfo.versionString())
                            .foregroundStyle(Color.secondaryText)
                    }
                    // Link: chạm vào thì mở trình duyệt.
                    Link(destination: URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!) {
                        Label("Mã nguồn trên GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } header: {
                    SectionHeader("Thông tin")
                }
            }
            .navigationTitle("Cài đặt")
            // Hộp thoại xác nhận, hiện khi confirmingClear == true.
            // Nút "Huỷ" được iOS tự thêm.
            .confirmationDialog(
                "Xoá tất cả việc đã xong?",
                isPresented: $confirmingClear,
                titleVisibility: .visible
            ) {
                Button("Xoá \(doneTodos.count) việc", role: .destructive, action: clearDone)
                    .accessibilityIdentifier("confirmClearButton")
            }
        }
    }

    /// Tên ngôn ngữ app đang dùng, viết bằng chính ngôn ngữ đó: "Tiếng Việt", "English".
    /// `Bundle.main.preferredLocalizations` cho biết iOS đã chọn bản dịch nào cho app.
    private var currentLanguageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "vi"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.capitalized(with: Locale(identifier: code))
    }

    /// Xoá mọi việc đã xong. SwiftData tự lưu, và các `@Query` ở tab khác tự cập nhật.
    private func clearDone() {
        for todo in doneTodos {
            context.delete(todo)
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(for: TodoItem.self, inMemory: true)
}
