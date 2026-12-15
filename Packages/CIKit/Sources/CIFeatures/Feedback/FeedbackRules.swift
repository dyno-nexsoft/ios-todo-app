import CIModels
import Foundation

// Logic "khi nào rung" và "hiệu ứng mức nào" (Bài 19). File này KHÔNG import SwiftUI: chạy unit test
// được cả trên Windows/Linux (`swift test`, xem Packages/CIKit/Package.swift). Phần đổi sang kiểu của SwiftUI
// (`SensoryFeedback`, `Animation`, `ContentTransition`) nằm ở Feedback+SwiftUI.swift.
// Giải thích đầy đủ: docs/bai-19-animation-va-haptics.md.

/// Loại phản hồi xúc giác (haptics) app dùng. Mỗi loại ứng với một `SensoryFeedback` của SwiftUI.
public enum Haptic: Equatable, Sendable {
    /// Build mình vừa bắt đầu chạy xong, thành công.
    case success
    /// Build mình vừa bắt đầu bị lỗi, hoặc kéo làm mới không tải được.
    case error
    /// Đổi lựa chọn (bộ lọc trạng thái).
    case selection
    /// Chạm nhẹ: kéo làm mới xong.
    case lightImpact
}

/// Một lần cần rung. Dùng làm `trigger` của `.sensoryFeedback`: SwiftUI chỉ rung khi giá trị ĐỔI,
/// nên `number` tăng mỗi lần để hai lần làm mới liên tiếp cùng kết quả vẫn rung cả hai.
public struct HapticEvent: Equatable, Sendable {
    public let number: Int
    /// `nil`: lần này không rung.
    public let haptic: Haptic?
}

/// Quy tắc chọn phản hồi xúc giác: so trạng thái cũ và mới.
///
/// Rung ít và có ý nghĩa: chỉ khi có kết quả người dùng đang chờ, hoặc ngay sau một thao tác của chính họ.
/// Tự làm mới định kỳ hay job của người khác đổi trạng thái thì không rung.
public enum HapticRules {
    /// Job đổi trạng thái khi đang xem chi tiết.
    /// - Parameter isOwnJob: job người dùng vừa tạo trong app (nút Build, "Chạy lại").
    /// - Returns: `.success` / `.error` khi job của mình vừa kết thúc; `nil` trong mọi trường hợp khác
    ///   (job của người khác, job chưa xong, job đã xong từ trước, bị huỷ, trạng thái lạ).
    public static func jobStateChanged(from old: JobState, to new: JobState, isOwnJob: Bool) -> Haptic? {
        // Chỉ lúc CHUYỂN từ chưa xong sang xong. Mở một job đã xong từ trước thì không rung.
        guard isOwnJob, !old.isFinished, new.isFinished else { return nil }
        return switch new {
        case .succeeded: .success
        case .failed: .error
        // Huỷ là do chính người dùng bấm (đã có hộp thoại xác nhận), không phải kết quả đang chờ.
        case .cancelled, .running, .queued, .unknown: nil
        }
    }

    /// Đổi bộ lọc trạng thái của danh sách job.
    public static func filterChanged(from old: JobState?, to new: JobState?) -> Haptic? {
        old == new ? nil : .selection
    }

    /// Kéo làm mới xong (không tính tự làm mới định kỳ).
    /// - Parameter failed: không tải được bản mới (mất mạng…).
    static func refreshFinished(failed: Bool) -> Haptic {
        failed ? .error : .lightImpact
    }
}

/// Mức hiệu ứng chuyển động của app.
public enum MotionLevel: Equatable, Sendable {
    /// Đầy đủ: icon đổi bằng hiệu ứng symbol, dòng job mới trượt vào, chữ số cuộn.
    case full
    /// Người dùng bật Giảm chuyển động (Reduce Motion): không có gì di chuyển, phóng to hay cuộn,
    /// chỉ còn mờ dần và đổi màu.
    case fadeOnly
    /// Không thêm hiệu ứng nào: UI test chụp ảnh và kiểm tra trợ năng, để không bắt được khung hình
    /// đang chuyển dở.
    case off

    /// - Parameters:
    ///   - reduceMotion: `accessibilityReduceMotion` của SwiftUI (Cài đặt › Trợ năng › Chuyển động).
    ///   - isUITesting: app đang chạy trong UI test (`LaunchArgument.uiTesting`).
    ///   - animationsInUITest: UI test xin bật hiệu ứng (`LaunchArgument.animations`) để video CI thấy được.
    public static func resolve(reduceMotion: Bool, isUITesting: Bool, animationsInUITest: Bool) -> MotionLevel {
        if isUITesting, !animationsInUITest { return .off }
        return reduceMotion ? .fadeOnly : .full
    }

    /// Được dùng hiệu ứng có di chuyển (dòng mới trượt vào, symbol phóng to, chữ số cuộn).
    public var allowsMovement: Bool { self == .full }
}
