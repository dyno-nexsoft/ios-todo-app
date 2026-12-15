import CIFeatures
import SwiftUI

// Bài 20: đặt `Telemetry` và giá trị các cờ Remote Config vào Environment của SwiftUI.
//
// `@Entry` (macro của SwiftUI) tạo khoá Environment có giá trị mặc định. Không dùng `.environment(object)`:
// View nào đọc mà chưa ai đặt (Preview, View tạo riêng) thì nhận bản không làm gì và cờ mặc định, không crash.
extension EnvironmentValues {
    /// Analytics và Crashlytics (CIApp.swift đặt bằng `.environment(\.telemetry, …)`).
    @Entry var telemetry: Telemetry = .disabled

    /// Các cờ Remote Config đang dùng. Đổi khi tải xong giá trị mới, View đang đọc tự vẽ lại.
    @Entry var featureFlags: FeatureFlagValues = .defaults
}
