// Tách khỏi BuildActivity.swift: ActivityKit chỉ có trên iOS. Trên Windows/Linux (`swift test`),
// `#if` bỏ cả file, còn BuildActivity.swift thì vẫn biên dịch và test được.
//
// Cả app lẫn widget extension cần dòng này: app để `Activity.request(...)`, extension để
// `ActivityConfiguration(for: BuildActivityAttributes.self)`. Khai báo một lần ở đây, trong chính module
// của `BuildActivityAttributes`: app và widget cùng `import CIModels` là có.
#if canImport(ActivityKit)
import ActivityKit

/// `ActivityAttributes` chỉ đòi `Codable` và một kiểu lồng tên `ContentState` (`Codable & Hashable`),
/// struct đã có sẵn cả hai, nên phần mở rộng trống.
extension BuildActivityAttributes: ActivityAttributes {}
#endif
