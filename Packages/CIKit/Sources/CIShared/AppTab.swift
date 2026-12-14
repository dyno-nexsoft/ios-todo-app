import Foundation

/// Các tab của app. `Hashable` để dùng làm `tag` và `selection` của TabView.
/// `String`: UI test chọn tab mở sẵn bằng tên (xem `LaunchArgument.tab`).
/// Nằm trong Shared/ để UI test dùng chung (xem LaunchArgument.swift).
enum AppTab: String, Hashable, CaseIterable {
    case jobs
    case build
    case status
    case settings
}
