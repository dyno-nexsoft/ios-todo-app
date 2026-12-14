import CIModels
import CINetworking
import CIWidgetUI
import SwiftUI
import Testing
import UIKit
@testable import CIApp

/// Vẽ widget thành ảnh PNG (19-widget-nho.png, 20-widget-vua.png) để xem giao diện trên CI.
///
/// UI test khó thêm widget lên màn hình chính của Simulator, nên ở đây vẽ thẳng view của widget
/// (module CIWidgetUI, cùng view widget extension dùng) bằng
/// `ImageRenderer` của SwiftUI. Phần riêng của WidgetKit (nền, lề) được làm lại gần giống:
/// nền trắng bo góc, lề 16 điểm như lề mặc định của widget.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: SwiftUI và UIKit không có trên Windows).
@MainActor
struct WidgetSnapshotTests {
    /// 9:41 UTC, giờ "đẹp" giống thanh trạng thái trong ảnh chụp của UI test.
    private let now = Date(timeIntervalSince1970: 1_800_006_060)

    @Test func rendersSmallWidget() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        try render(summary, layout: .small, name: "19-widget-nho")
    }

    @Test func rendersMediumWidget() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        try render(summary, layout: .medium, name: "20-widget-vua")
    }

    /// Trường hợp không có App Group (cài bằng Apple ID miễn phí): widget vẫn vẽ được, không trống trơn.
    @Test func rendersEmptyState() throws {
        let picture = try renderImage(of: nil, layout: .small)
        #expect(picture.size.width > 0)
    }

    // MARK: - Vẽ

    private func render(_ summary: JobSummary?, layout: JobSummaryWidgetLayout, name: String) throws {
        let picture = try renderImage(of: summary, layout: layout)
        let png = try #require(picture.pngData())
        #expect(!png.isEmpty)

        // Giống `snapshot()` của UI test: CI đặt SCREENSHOT_DIR qua TEST_RUNNER_SCREENSHOT_DIR.
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func renderImage(of summary: JobSummary?, layout: JobSummaryWidgetLayout) throws -> UIImage {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let widget = JobSummaryWidgetView(summary: summary, layout: layout)
            .padding(16)
            .frame(width: layout.size.width, height: layout.size.height)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(24)
            .background(Color(red: 0.90, green: 0.92, blue: 0.96))   // "hình nền" màn hình chính
            // Tiếng Việt và giờ UTC cố định: ảnh giống nhau ở mọi lần chạy, mọi máy.
            .environment(\.locale, Locale(identifier: "vi_VN"))
            .environment(\.timeZone, utc)
            .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: widget)
        renderer.scale = 3
        return try #require(renderer.uiImage, "ImageRenderer không vẽ được widget")
    }
}
