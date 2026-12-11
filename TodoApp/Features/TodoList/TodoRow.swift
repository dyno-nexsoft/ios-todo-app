import SwiftUI

struct TodoRow: View {
    let todo: TodoItem

    var body: some View {
        Button {
            todo.done.toggle()
        } label: {
            HStack {
                Image(systemName: todo.done ? "checkmark.circle.fill" : "circle")
                    // Hai nhánh của toán tử ? : phải cùng kiểu, nên ghi rõ Color.
                    .foregroundStyle(todo.done ? Color.green : Color.secondary)
                    .font(.title3)
                Text(todo.title)
                    .strikethrough(todo.done)
                    .foregroundStyle(todo.done ? .secondary : .primary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("todo-\(todo.title)")
        .accessibilityValue(todo.done ? "Đã xong" : "Chưa xong")
    }
}
