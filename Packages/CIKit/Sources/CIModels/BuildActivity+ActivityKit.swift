import ActivityKit

// Tách khỏi BuildActivity.swift: ActivityKit chỉ có trên nền tảng Apple. File này KHÔNG nằm trong
// Package.swift (chạy `swift test` trên Windows), còn BuildActivity.swift thì có.
//
// Cả app lẫn widget extension cần dòng này: app để `Activity.request(...)`, extension để
// `ActivityConfiguration(for: BuildActivityAttributes.self)`.

/// `ActivityAttributes` chỉ đòi `Codable` và một kiểu lồng tên `ContentState` (`Codable & Hashable`),
/// struct đã có sẵn cả hai, nên phần mở rộng trống.
extension BuildActivityAttributes: ActivityAttributes {}
