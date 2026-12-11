import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<TodoItem> { $0.done == true }) private var doneTodos: [TodoItem]
    @State private var confirmingClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Giao diện") {
                    Picker("Chế độ màu", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                }

                Section {
                    Button("Xoá \(doneTodos.count) việc đã xong", role: .destructive) {
                        confirmingClear = true
                    }
                    .disabled(doneTodos.isEmpty)
                    .accessibilityIdentifier("clearDoneButton")
                } header: {
                    Text("Dữ liệu")
                } footer: {
                    Text("Thao tác này không hoàn tác được.")
                }

                Section("Thông tin") {
                    LabeledContent("Phiên bản", value: AppInfo.versionString())
                    Link(destination: URL(string: "https://github.com/dyno-nexsoft/ios-todo-app")!) {
                        Label("Mã nguồn trên GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
            }
            .navigationTitle("Cài đặt")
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
