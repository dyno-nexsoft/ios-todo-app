import Foundation

/// Bộ lọc danh sách. Logic thuần, không phụ thuộc UI, nên unit test được.
enum TodoFilter: String, CaseIterable, Identifiable {
    // rawValue là mã nội bộ, không hiển thị. Chữ hiển thị nằm ở `title` để dịch được.
    case all
    case pending
    case done

    var id: Self { self }

    /// Tên hiển thị trên Picker.
    /// `LocalizedStringResource`: chuỗi được tra trong String Catalog theo ngôn ngữ của máy.
    /// Nếu trả về `String` thường thì `Text(...)` sẽ hiển thị nguyên văn, không dịch.
    var title: LocalizedStringResource {
        switch self {
        case .all: "Tất cả"
        case .pending: "Chưa xong"
        case .done: "Đã xong"
        }
    }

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
