import Foundation
import SwiftData

/// Dữ liệu mẫu: dùng cho UI test (tham số "-seed-sample-data") và Xcode Preview.
enum SampleData {
    static let items: [(title: String, done: Bool)] = [
        ("Học Swift cơ bản", true),
        ("Học SwiftUI", true),
        ("Viết unit test", false),
        ("Thiết kế Design System", false),
        ("Đọc Human Interface Guidelines", false),
    ]

    @MainActor
    static func insert(into context: ModelContext) {
        let start = Date.now
        for (offset, item) in items.enumerated() {
            context.insert(TodoItem(
                title: item.title,
                done: item.done,
                createdAt: start.addingTimeInterval(Double(offset))
            ))
        }
    }
}
