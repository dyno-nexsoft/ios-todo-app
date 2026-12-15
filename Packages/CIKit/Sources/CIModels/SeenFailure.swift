import Foundation

// Bài 27: nút "Đã xem" trên widget (widget tương tác, iOS 17). Xem docs/bai-27-widget-tuong-tac.md.
//
// Bấm nút thì một App Intent chạy TRONG TIẾN TRÌNH CỦA WIDGET (không phải của app), ghi id job lỗi vào
// App Group, rồi iOS vẽ lại widget. Lúc vẽ, widget đọc lại id đó và quyết định hiện gì (`SeenFailureStatus`).
// Dùng chung cho widget extension (ghi và đọc) và app (ảnh widget trong unit test), nên nằm ở CIModels.
//
// Logic thuần (chỉ Foundation): chạy được `swift test` trên Windows.

/// Job lỗi gần nhất trên widget, sau khi tính đến nút "Đã xem".
public enum SeenFailureStatus: Equatable, Sendable {
    /// Không có job lỗi (hoặc chưa có bản tóm tắt): không có gì để bấm.
    case noFailure
    /// Có job lỗi người dùng chưa bấm "Đã xem": hiện đỏ, kèm nút.
    case new(JobSummary.Failure)
    /// Người dùng đã bấm "Đã xem" đúng job lỗi này: hiện mờ, không còn nút.
    case seen(JobSummary.Failure)

    /// So id job lỗi gần nhất với id đã bấm "Đã xem". Có job lỗi MỚI (id khác) thì lại hiện đỏ:
    /// không cần xoá id cũ, nó tự hết tác dụng.
    public init(summary: JobSummary?, seenFailureID: String?) {
        guard let failure = summary?.latestFailure else {
            self = .noFailure
            return
        }
        self = failure.id == seenFailureID ? .seen(failure) : .new(failure)
    }

    /// Có hiện nút "Đã xem" không: chỉ khi còn job lỗi chưa xem.
    public var showsSeenButton: Bool {
        if case .new = self { return true }
        return false
    }
}

/// Đọc và ghi id job lỗi người dùng đã bấm "Đã xem" trên widget, trong UserDefaults của App Group.
///
/// Khoá riêng, không ghi vào `JobSummary`: bản tóm tắt do app ghi, còn id này do widget ghi. Hai chương
/// trình ghi hai khoá khác nhau thì không bên nào ghi đè dữ liệu của bên kia.
///
/// Cài bằng Apple ID miễn phí mà không được cấp App Group: widget vẫn ghi vào kho riêng của nó, nút vẫn chạy
/// (nhưng widget khi đó hiện "Chưa có dữ liệu" nên không có nút để bấm, xem JobSummaryStore.swift).
public struct SeenFailureStore {
    /// Khoá trong UserDefaults. Đổi ý nghĩa giá trị thì đổi số phiên bản ở đây.
    public static let key = "widget.seenFailureID.v1"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Kho trong App Group, cùng App Group với bản tóm tắt job.
    public static func appGroup() -> SeenFailureStore? {
        UserDefaults(suiteName: JobSummaryStore.appGroupID).map(SeenFailureStore.init(defaults:))
    }

    /// Id job lỗi đã bấm "Đã xem" gần nhất. `nil`: chưa bấm lần nào.
    public func load() -> String? {
        guard let id = defaults.string(forKey: Self.key), !id.isEmpty else { return nil }
        return id
    }

    /// Ghi id job lỗi vừa bấm "Đã xem". Chỉ giữ MỘT id (job lỗi gần nhất), id mới thay id cũ.
    /// - Returns: `false` nếu id rỗng (không ghi gì).
    @discardableResult
    public func markSeen(_ id: String) -> Bool {
        guard !id.isEmpty else { return false }
        defaults.set(id, forKey: Self.key)
        return true
    }

    public func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
