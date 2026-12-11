import SwiftUI

struct AddTodoView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @FocusState private var isFocused: Bool
    let onAdd: (String) -> Void

    private var normalizedTitle: String? { TodoValidator.normalizedTitle(title) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Ví dụ: Đi chợ", text: $title)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityIdentifier("titleField")
            }
            .navigationTitle("Việc mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Thêm", action: save)
                        .disabled(normalizedTitle == nil)
                        .accessibilityIdentifier("saveButton")
                }
            }
            .onAppear { isFocused = true }
        }
    }

    private func save() {
        guard let normalizedTitle else { return }
        onAdd(normalizedTitle)
        dismiss()
    }
}

#Preview {
    AddTodoView { _ in }
}
