import Foundation

/// Số liệu thống kê, tính từ danh sách việc. Logic thuần nên unit test được.
struct TodoStats: Equatable {
    let total: Int
    let done: Int

    init(items: [TodoItem]) {
        total = items.count
        done = items.filter(\.done).count
    }

    var pending: Int { total - done }

    /// Tỉ lệ hoàn thành từ 0 đến 1.
    var completionRate: Double {
        total == 0 ? 0 : Double(done) / Double(total)
    }
}
