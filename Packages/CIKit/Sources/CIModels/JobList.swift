import Foundation

/// Logic thuần cho danh sách job, tách khỏi ViewModel để unit test.
package enum JobList {
    /// Gộp trang mới nhất (vừa tải lại) vào danh sách đang hiển thị.
    ///
    /// Người dùng đã cuộn xuống tải thêm 3 trang, rồi app tự làm mới trang đầu mỗi 5 giây.
    /// Nếu thay cả danh sách bằng trang đầu, các trang đã tải biến mất và danh sách nhảy lên đầu.
    /// Cách gộp: lấy trang mới, rồi nối phần cũ nằm SAU job cuối của trang mới.
    ///
    /// - Returns: danh sách mới và `true` nếu phần cũ được giữ lại (khi đó giữ nguyên con trỏ trang sau).
    package static func merge(head: [Job], into existing: [Job]) -> (jobs: [Job], keptTail: Bool) {
        guard let lastHead = head.last,
              let index = existing.firstIndex(where: { $0.id == lastHead.id })
        else {
            return (head, false)
        }
        let tail = existing[(index + 1)...]
        return (head + tail, !tail.isEmpty)
    }

    /// Thêm trang cũ hơn vào cuối, bỏ job trùng (job mới tạo đẩy các job xuống, nên trang sau
    /// có thể lặp lại vài job đã có).
    package static func appendPage(_ page: [Job], to existing: [Job]) -> [Job] {
        let known = Set(existing.map(\.id))
        return existing + page.filter { !known.contains($0.id) }
    }
}
