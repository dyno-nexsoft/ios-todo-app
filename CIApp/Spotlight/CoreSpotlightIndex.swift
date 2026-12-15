import CIFeatures
import CIShared
import CoreSpotlight
import Foundation
import os
import UniformTypeIdentifiers

/// Ghi lại hoạt động của chỉ mục Spotlight vào unified log của iOS (xem bằng app Console trên Mac).
let spotlightLog = Logger(subsystem: "io.github.dynonexsoft.ciapp", category: "spotlight")

/// Ghi job vào chỉ mục Spotlight của iPhone bằng Core Spotlight (Bài 23).
///
/// Chỉ mục nằm trên máy, do iOS giữ: app tắt rồi vẫn tìm được. Người dùng chạm vào kết quả thì iOS
/// mở app với một `NSUserActivity` loại `CSSearchableItemActionType` (xem `.onContinueUserActivity`
/// trong RootView).
///
/// Swift 6: các hàm ở đây ĐỒNG BỘ, chạy trên main thread (`JobSpotlightIndexing` là `@MainActor`), và
/// dùng bản có completion handler của Core Spotlight. Closure đánh dấu `@Sendable` rõ ràng: iOS gọi nó
/// trên luồng khác, mà closure viết trong code `@MainActor` không có `@Sendable` thì bị coi là thuộc
/// main actor, Swift 6 dừng app khi thấy nó chạy sai luồng. Bên trong chỉ ghi log (Logger là Sendable).
///
/// Nằm trong target app (Core Spotlight chỉ có trên nền tảng Apple). Logic đổi Job thành nội dung tìm
/// kiếm nằm ở JobSpotlight.swift (module CIFeatures) và có unit test.
struct CoreSpotlightIndex: JobSpotlightIndexing {
    func index(_ entries: [JobSpotlightEntry]) {
        // Một số máy (hoặc Simulator cũ) không có Spotlight: bỏ qua, app vẫn chạy bình thường
        guard CSSearchableIndex.isIndexingAvailable(), !entries.isEmpty else { return }
        let items = entries.map { Self.item(for: $0) }
        // Closure `@Sendable` không được giữ `items` (CSSearchableItem không Sendable): chỉ giữ con số
        let count = items.count
        CSSearchableIndex.default().indexSearchableItems(items) { @Sendable error in
            if let error {
                spotlightLog.error("Ghi chỉ mục lỗi: \(String(describing: error), privacy: .public)")
            } else {
                spotlightLog.notice("Đã ghi \(count, privacy: .public) job vào chỉ mục")
            }
        }
    }

    func removeAll() {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        CSSearchableIndex.default()
            .deleteSearchableItems(withDomainIdentifiers: [JobSpotlight.domainIdentifier]) { @Sendable error in
                if let error {
                    spotlightLog.error("Xoá chỉ mục lỗi: \(String(describing: error), privacy: .public)")
                } else {
                    spotlightLog.notice("Đã xoá chỉ mục job")
                }
            }
    }

    /// Đổi nội dung tìm kiếm thành mục của Core Spotlight.
    private static func item(for entry: JobSpotlightEntry) -> CSSearchableItem {
        // `.text`: loại nội dung chung cho mục chỉ có chữ (UTType, framework UniformTypeIdentifiers)
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = entry.title
        attributes.contentDescription = entry.contentDescription
        attributes.keywords = entry.keywords
        return CSSearchableItem(
            uniqueIdentifier: entry.uniqueIdentifier,
            domainIdentifier: JobSpotlight.domainIdentifier,
            attributeSet: attributes
        )
    }
}

extension JobSpotlight {
    /// Loại `NSUserActivity` iOS gửi khi người dùng chạm vào một kết quả Spotlight của app.
    /// Đưa ra đây để RootView (import SwiftUI) không phải import thêm CoreSpotlight.
    static let openActivityType = CSSearchableItemActionType

    /// Deep link của kết quả Spotlight người dùng vừa chạm. iOS đặt id của mục (`uniqueIdentifier`)
    /// vào `userInfo` với khoá `CSSearchableItemActivityIdentifier`.
    static func deepLink(from activity: NSUserActivity) -> DeepLink? {
        guard activity.activityType == CSSearchableItemActionType,
              let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
        else { return nil }
        return deepLink(forIdentifier: identifier)
    }

    /// `NSUserActivity` giống hệt cái iOS đưa cho app khi người dùng chạm vào job này trong Spotlight.
    /// Chỉ UI test dùng (`LaunchArgument.spotlightResult`): XCTest không điều khiển được Spotlight.
    static func activity(forJobID id: String) -> NSUserActivity {
        let activity = NSUserActivity(activityType: CSSearchableItemActionType)
        activity.userInfo = [CSSearchableItemActivityIdentifier: uniqueIdentifier(forJobID: id)]
        return activity
    }
}
