import SwiftData
import SwiftUI

struct TodoListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TodoItem.createdAt) private var todos: [TodoItem]
    @State private var filter: TodoFilter = .all
    @State private var showingAdd = false

    private var visibleTodos: [TodoItem] { filter.apply(to: todos) }
    private var remaining: Int { TodoFilter.pending.apply(to: todos).count }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Bộ lọc", selection: $filter) {
                        ForEach(TodoFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Còn \(remaining) việc") {
                    ForEach(visibleTodos) { todo in
                        TodoRow(todo: todo)
                    }
                    .onDelete(perform: delete)
                }
            }
            .overlay {
                if todos.isEmpty {
                    ContentUnavailableView(
                        "Chưa có việc nào",
                        systemImage: "checklist",
                        description: Text("Bấm + để thêm việc mới")
                    )
                }
            }
            .navigationTitle("Việc cần làm")
            .toolbar {
                Button("Thêm", systemImage: "plus") { showingAdd = true }
                    .accessibilityIdentifier("addButton")
            }
            .sheet(isPresented: $showingAdd) {
                AddTodoView { title in
                    context.insert(TodoItem(title: title))
                }
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        let items = visibleTodos
        for index in offsets {
            context.delete(items[index])
        }
    }
}

#Preview {
    TodoListView()
        .modelContainer(for: TodoItem.self, inMemory: true)
}
