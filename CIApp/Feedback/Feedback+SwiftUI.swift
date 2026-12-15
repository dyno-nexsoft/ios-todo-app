import CIFeatures
import SwiftUI

// Đổi quy tắc thuần ở FeedbackRules.swift sang kiểu của SwiftUI (Bài 19).
// Xem docs/bai-19-animation-va-haptics.md.

extension Haptic {
    /// Phản hồi của SwiftUI (iOS 17) cho `.sensoryFeedback`. Trên máy không có Taptic Engine
    /// (Simulator, iPad) thì không có gì xảy ra.
    var sensoryFeedback: SensoryFeedback {
        switch self {
        case .success: .success
        case .error: .error
        case .selection: .selection
        case .lightImpact: .impact(weight: .light)
        }
    }
}

extension MotionLevel {
    /// Mức hiệu ứng lúc này: theo Giảm chuyển động của người dùng và chế độ UI test.
    /// - Parameter reduceMotion: đọc từ `@Environment(\.accessibilityReduceMotion)` trong View.
    static func current(reduceMotion: Bool) -> MotionLevel {
        resolve(reduceMotion: reduceMotion,
                isUITesting: AppEnvironment.isUITesting,
                animationsInUITest: AppEnvironment.showsAnimationsInUITest)
    }

    /// Animation khi một giá trị đổi (trạng thái job, con số): màu và icon chuyển mượt.
    /// Giảm chuyển động thì vẫn mờ dần (không có gì di chuyển), nhưng không nảy như `.smooth`.
    var change: Animation? {
        switch self {
        case .full: .smooth
        case .fadeOnly: .easeInOut(duration: 0.2)
        case .off: nil
        }
    }

    /// Animation khi danh sách thêm, bớt dòng. Dòng mới trượt vào và các dòng khác dịch xuống là
    /// chuyển động, nên Giảm chuyển động thì dòng hiện ra ngay, không animation.
    var listChange: Animation? {
        allowsMovement ? .smooth : nil
    }

    /// Đổi icon SF Symbols (đang chờ → đang chạy → xong): icon cũ thu nhỏ, icon mới phóng to (`.replace`).
    /// Giảm chuyển động thì chỉ mờ chéo.
    var symbolTransition: ContentTransition {
        switch self {
        case .full: .symbolEffect(.replace)
        case .fadeOnly: .opacity
        case .off: .identity
        }
    }

    /// Đổi chữ (tên trạng thái): mờ chéo. `.identity` khi tắt hiệu ứng.
    var textTransition: ContentTransition {
        self == .off ? .identity : .opacity
    }

    /// Đổi con số: chữ số cuộn lên/xuống theo chiều tăng giảm (`numericText`).
    /// Giảm chuyển động thì chỉ mờ chéo, vì chữ số cuộn là chuyển động.
    func numberTransition(_ value: Int) -> ContentTransition {
        switch self {
        case .full: .numericText(value: Double(value))
        case .fadeOnly: .opacity
        case .off: .identity
        }
    }
}
