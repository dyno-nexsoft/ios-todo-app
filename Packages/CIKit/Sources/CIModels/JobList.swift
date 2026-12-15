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

    /// Áp một job vừa đổi (sự kiện `job_upsert` của luồng trạng thái, Bài 32) vào danh sách đang hiện.
    ///
    /// - Job đã có trong danh sách: thay tại chỗ (không nhảy vị trí).
    /// - Job chưa có: chỉ thêm lên đầu nếu nó mới hơn job đầu tiên (job vừa tạo). Job cũ hơn nằm ở trang
    ///   chưa tải tới: bỏ qua, cuộn tới đó thì tải sau.
    /// - `filter`: danh sách máy chủ đã lọc theo trạng thái này. Job không còn đúng trạng thái thì bỏ ra.
    package static func upsert(_ job: Job, into existing: [Job], filter: JobState?) -> [Job] {
        var jobs = existing
        let index = jobs.firstIndex(where: { $0.id == job.id })
        if let filter, job.state != filter {
            if let index { jobs.remove(at: index) }
            return jobs
        }
        if let index {
            jobs[index] = job
        } else if isNewest(job, comparedTo: jobs.first) {
            jobs.insert(job, at: 0)
        }
        return jobs
    }

    /// `job` mới hơn (hoặc bằng) `first`. Danh sách trống, hay thiếu thông tin để so: coi như mới.
    private static func isNewest(_ job: Job, comparedTo first: Job?) -> Bool {
        guard let first else { return true }
        if let number = job.runNumber, let firstNumber = first.runNumber { return number >= firstNumber }
        if let created = job.createdAt, let firstCreated = first.createdAt { return created >= firstCreated }
        return true
    }

    /// Bỏ một job khỏi danh sách (sự kiện `job_removed`).
    package static func remove(id: String, from existing: [Job]) -> [Job] {
        existing.filter { $0.id != id }
    }
}
