import Foundation

/// Bộ lọc danh sách. Logic thuần, không phụ thuộc UI, nên unit test được.
enum TodoFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case pending = "Chưa xong"
    case done = "Đã xong"

    var id: Self { self }

    func apply(to items: [TodoItem]) -> [TodoItem] {
        switch self {
        case .all: items
        case .pending: items.filter { !$0.done }
        case .done: items.filter(\.done)
        }
    }
}

/// Kiểm tra và làm sạch tiêu đề người dùng nhập.
enum TodoValidator {
    static let maxLength = 100

    /// Trả về tiêu đề đã bỏ khoảng trắng thừa, hoặc `nil` nếu rỗng hay quá dài.
    static func normalizedTitle(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxLength else { return nil }
        return trimmed
    }
}
