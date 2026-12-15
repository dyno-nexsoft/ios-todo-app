import ActivityKit
import CIModels
import CIWidgetUI
import SwiftUI
import WidgetKit

/// Live Activity theo dõi một build (Bài 14): màn hình khoá và Dynamic Island.
///
/// App tạo Live Activity bằng `Activity.request(...)` (CIApp/LiveActivity/LiveBuildActivities.swift),
/// còn giao diện thì do extension này vẽ, giống widget. iOS tìm `ActivityConfiguration` có cùng kiểu
/// `BuildActivityAttributes` trong widget bundle của app (CIAppWidgetBundle.swift).
///
/// Giao diện nằm ở module CIWidgetUI (Packages/CIKit/Sources/CIWidgetUI/BuildActivityViews.swift) để unit
/// test của app vẽ được thành ảnh.
struct BuildLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BuildActivityAttributes.self) { context in
            // Màn hình khoá, và banner trên iPhone không có Dynamic Island
            BuildActivityLockScreenView(attributes: context.attributes, state: context.state,
                                        isStale: context.isStale)
                .padding(16)
                // Chạm vào Live Activity: mở chi tiết job (deep link của Bài 9)
                .widgetURL(context.attributes.link.url)
        } dynamicIsland: { context in
            DynamicIsland {
                // Mở rộng: chạm giữ vào Dynamic Island
                DynamicIslandExpandedRegion(.leading) {
                    BuildActivityIslandRegion(region: .leading, attributes: context.attributes, state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    BuildActivityIslandRegion(region: .trailing, attributes: context.attributes, state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    BuildActivityIslandRegion(region: .center, attributes: context.attributes, state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    BuildActivityIslandRegion(region: .bottom, attributes: context.attributes, state: context.state)
                }
            } compactLeading: {
                BuildActivityIslandRegion(region: .compactLeading, attributes: context.attributes, state: context.state)
            } compactTrailing: {
                BuildActivityIslandRegion(region: .compactTrailing, attributes: context.attributes, state: context.state)
            } minimal: {
                BuildActivityIslandRegion(region: .minimal, attributes: context.attributes, state: context.state)
            }
            .widgetURL(context.attributes.link.url)
            // Viền màu quanh Dynamic Island theo trạng thái job
            .keylineTint(context.state.phase.color)
        }
    }
}
