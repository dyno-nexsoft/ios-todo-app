import CIModels
import Foundation

// Tách khỏi JobsView.swift (target app) để không phụ thuộc SwiftUI: nằm trong module CIFeatures,
// unit test chạy được trên Windows/Linux (xem docs/bai-17-tim-kiem-va-chia-se.md).

/// Tìm kiếm và lọc danh sách job ĐÃ TẢI về máy, kể cả danh sách lưu offline (Bài 17).
///
/// Hàm thuần: không gọi mạng, không đọc ngôn ngữ của máy. Cùng đầu vào luôn ra cùng kết quả,
/// nên test được hết các trường hợp mà không cần Simulator.
enum JobSearch {
    /// Tham số của job được coi là "nhánh / commit" (máy chủ khác nhau đặt tên khác nhau).
    static let referenceParameterKeys = ["branch", "commit", "ref", "sha", "tag"]

    /// Các job khớp ô tìm kiếm VÀ bộ lọc trạng thái, giữ nguyên thứ tự.
    /// - Parameters:
    ///   - query: chữ người dùng gõ. Rỗng (hoặc chỉ có khoảng trắng) = không lọc theo chữ.
    ///     Nhiều từ thì job phải chứa ĐỦ các từ, ở trường nào cũng được: "test sync".
    ///   - state: `nil` = mọi trạng thái.
    ///   - displayName: tên dễ đọc đang hiện trên màn hình ("Chạy test"). Tên này được dịch
    ///     (`LocalizedStringResource`, chỉ có trên Apple) nên View truyền vào, file này không tự tính.
    static func filter(
        _ jobs: [Job],
        query: String,
        state: JobState?,
        displayName: (Job) -> String? = { _ in nil }
    ) -> [Job] {
        let terms = terms(of: query)
        return jobs.filter { job in
            if let state, job.state != state { return false }
            guard !terms.isEmpty else { return true }
            let text = searchableText(of: job, displayName: displayName(job))
            return terms.allSatisfy { text.contains($0) }
        }
    }

    /// Tách chữ đã gõ thành các từ đã chuẩn hoá: "  Chạy   TEST " → ["chay", "test"].
    static func terms(of query: String) -> [String] {
        normalize(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Mọi chữ có thể tìm của một job, đã chuẩn hoá, mỗi trường một dòng.
    ///
    /// Gồm: mã job ("j-demo-107"), tên action ("xcode.test"), tên dễ đọc ("Chạy test"),
    /// số lần chạy ("#107") và nhánh/commit trong tham số. Các trường cách nhau bằng "\n",
    /// mà từ tìm kiếm không chứa khoảng trắng, nên một từ không bao giờ khớp "nối" qua hai trường.
    static func searchableText(of job: Job, displayName: String?) -> String {
        var parts = [job.id, job.title]
        if let displayName { parts.append(displayName) }
        if let runNumber = job.runNumber { parts.append("#\(runNumber)") }
        for key in referenceParameterKeys {
            if let value = job.actionParams?[key]?.stringValue { parts.append(value) }
        }
        return normalize(parts.joined(separator: "\n"))
    }

    /// Chuẩn hoá để so sánh: chữ thường, bỏ dấu tiếng Việt. "Đóng GÓI" → "dong goi".
    ///
    /// `.diacriticInsensitive` bỏ các dấu ghép được (sắc, huyền, mũ, móc…), nhưng "đ" là một chữ
    /// riêng trong Unicode (U+0111), không phải "d" + dấu, nên phải tự đổi.
    /// `locale: nil`: cách so sánh không đổi theo ngôn ngữ của máy.
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
    }
}
