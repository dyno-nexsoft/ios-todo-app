import SwiftUI

/// Chế độ màu người dùng chọn trong Cài đặt. Lưu bằng @AppStorage (UserDefaults).
enum AppAppearance: String, CaseIterable, Identifiable {
    // ⚠️ rawValue đã được lưu trong máy người dùng: không đổi tên các giá trị này.
    case system
    case light
    case dark

    static let storageKey = "appearance"

    var id: Self { self }

    /// Tên hiển thị, dịch được (xem giải thích ở `TodoFilter.title`).
    var title: LocalizedStringResource {
        switch self {
        case .system: "Theo hệ thống"
        case .light: "Sáng"
        case .dark: "Tối"
        }
    }

    /// `nil` nghĩa là để iOS tự quyết theo cài đặt của máy.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
