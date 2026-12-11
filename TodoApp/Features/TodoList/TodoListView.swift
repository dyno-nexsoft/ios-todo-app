import SwiftData
import SwiftUI

/// Màn hình chính (tab "Việc cần làm"): bộ lọc, danh sách việc, nút thêm việc.
///
/// Luồng dữ liệu:
/// - Dữ liệu gốc nằm trong SwiftData. `@Query` đọc ra và **tự cập nhật** khi dữ liệu đổi.
/// - Thêm hoặc xoá đi qua `modelContext`. SwiftData tự lưu, nên View không cần gọi `save()`.
/// - `filter` và `showingAdd` là trạng thái giao diện riêng của màn này, nên dùng `@State`.
struct TodoListView: View {
    /// "Cửa" để ghi vào database (insert, delete), do `.modelContainer(...)` ở `TodoApp` cung cấp.
    /// `@Environment` lấy giá trị mà View cha (hoặc hệ thống) đã đặt sẵn trong môi trường.
    @Environment(\.modelContext) private var context

    /// Toàn bộ việc, sắp theo thời gian tạo (cũ ở trên). Thêm, xoá hay sửa một việc
    /// thì `@Query` tự đọc lại, và `body` được vẽ lại.
    @Query(sort: \TodoItem.createdAt) private var todos: [TodoItem]

    /// Bộ lọc đang chọn (Tất cả / Chưa xong / Đã xong). `@State`: View sở hữu, đổi thì vẽ lại.
    @State private var filter: TodoFilter = .all

    /// `true` thì sheet "Việc mới" hiện lên. Sheet đóng thì SwiftUI tự đặt lại `false`.
    @State private var showingAdd = false

    /// Danh sách sau khi lọc. Đây là computed property: tính lại mỗi lần `body` chạy,
    /// không lưu ở đâu cả, nên luôn khớp với `todos` và `filter`.
    private var visibleTodos: [TodoItem] { filter.apply(to: todos) }

    /// Số việc chưa xong, hiện ở tiêu đề Section.
    private var remaining: Int { TodoFilter.pending.apply(to: todos).count }

    var body: some View {
        // NavigationStack: cung cấp thanh tiêu đề, toolbar, và khả năng đẩy màn hình mới.
        NavigationStack {
            // List: danh sách cuộn được, có sẵn kiểu "nhóm" giống app Cài đặt của iOS.
            List {
                Section {
                    // Picker gắn với `$filter`: dấu $ tạo Binding, để Picker GHI được vào State.
                    Picker("Bộ lọc", selection: $filter) {
                        // ForEach tạo một lựa chọn cho mỗi case. `.tag` cho Picker biết
                        // lựa chọn này ứng với giá trị nào của `filter`.
                        ForEach(TodoFilter.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)   // hiển thị dạng các nút liền nhau
                }

                // Section có tiêu đề. Chuỗi có \(...) được nội suy, nên tự đổi theo số việc.
                // Trong String Catalog, khoá của chuỗi này là "Còn %lld việc" (%lld là chỗ của số Int),
                // và bản tiếng Anh có dạng số ít/số nhiều: "1 task left" / "3 tasks left".
                Section {
                    // ForEach trên mảng TodoItem: SwiftUI dùng id (do @Model cung cấp)
                    // để biết dòng nào thêm, dòng nào mất, và chạy animation đúng.
                    ForEach(visibleTodos) { todo in
                        TodoRow(todo: todo)
                    }
                    // .onDelete bật thao tác "vuốt sang trái để xoá" cho các dòng trong ForEach.
                    .onDelete(perform: delete)
                } header: {
                    // SectionHeader (Design System) thay cho kiểu chữ xám mặc định,
                    // vốn không đủ tương phản (accessibility audit báo lỗi ở Bài 7).
                    SectionHeader("Còn \(remaining) việc")
                }
            }
            // .overlay: vẽ đè một View lên trên List. Ở đây chỉ hiện khi chưa có việc nào.
            .overlay {
                if todos.isEmpty {
                    // ContentUnavailableView: màn "trống" chuẩn của iOS (icon, tiêu đề, mô tả).
                    ContentUnavailableView(
                        "Chưa có việc nào",
                        systemImage: "checklist",
                        description: Text("Bấm + để thêm việc mới")
                    )
                }
            }
            .navigationTitle("Việc cần làm")   // tiêu đề lớn trên đầu màn hình
            // .toolbar: đặt nút lên thanh điều hướng (mặc định ở góc phải).
            .toolbar {
                Button("Thêm", systemImage: "plus") { showingAdd = true }
                    // Định danh để UI test tìm ra nút này, người dùng không nhìn thấy.
                    .accessibilityIdentifier("addButton")
            }
            // .sheet: màn hình trượt từ dưới lên, hiện khi `showingAdd == true`.
            .sheet(isPresented: $showingAdd) {
                // Truyền một closure cho AddTodoView: khi người dùng bấm "Thêm",
                // AddTodoView gọi closure này kèm tiêu đề đã làm sạch.
                AddTodoView { title in
                    context.insert(TodoItem(title: title))
                }
            }
        }
    }

    /// Xoá các dòng người dùng vừa vuốt.
    /// - Parameter offsets: vị trí các dòng **trong danh sách đang hiển thị** (đã lọc),
    ///   nên phải lấy phần tử từ `visibleTodos` chứ không phải `todos`.
    private func delete(at offsets: IndexSet) {
        let items = visibleTodos
        for index in offsets {
            context.delete(items[index])
        }
    }
}

// #Preview: xem trước giao diện ngay trong Xcode mà không cần chạy app.
// `inMemory: true`: dùng database tạm, không đụng dữ liệu thật.
#Preview {
    TodoListView()
        .modelContainer(for: TodoItem.self, inMemory: true)
}
