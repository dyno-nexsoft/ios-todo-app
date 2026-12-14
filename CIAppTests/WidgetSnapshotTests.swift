import CIModels
import CINetworking
import CIWidgetUI
import SwiftUI
import Testing
import UIKit
@testable import CIApp

/// Vẽ widget thành ảnh PNG (19-widget-nho.png, 20-widget-vua.png; Bài 27: 37-widget-nut-nho.png,
/// 38-widget-nut-vua.png có nút "Đã xem") để xem giao diện trên CI.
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

    // MARK: - Widget tương tác (Bài 27)

    /// Widget nhỏ có nút "Đã xem" (chỉ biểu tượng) cạnh dòng job lỗi.
    @Test func rendersSmallWidgetWithSeenButton() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        try renderView(interactiveWidget(summary, layout: .small, seenFailureID: nil), layout: .small, name: "37-widget-nut-nho")
    }

    /// Widget vừa có nút "Đã xem" ở dòng dưới cùng.
    @Test func rendersMediumWidgetWithSeenButton() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        try renderView(interactiveWidget(summary, layout: .medium, seenFailureID: nil), layout: .medium, name: "38-widget-nut-vua")
    }

    /// Đã bấm "Đã xem": vẫn vẽ được, và không còn nút (vẽ thử với nút làm hỏng test nếu nút còn hiện).
    @Test func rendersSeenState() throws {
        let summary = JobSummary(jobs: DemoCIServer.sampleJobs(now: now), now: now)
        let failure = try #require(summary.latestFailure)
        #expect(!SeenFailureStatus(summary: summary, seenFailureID: failure.id).showsSeenButton)
        let picture = try renderImage(ofView: interactiveWidget(summary, layout: .medium, seenFailureID: failure.id), layout: .medium)
        #expect(picture.size.width > 0)
    }

    /// Widget như trong CIAppWidget/JobSummaryWidget.swift, nhưng nút là `Button` thường thay cho
    /// `Button(intent:)` (ImageRenderer chỉ vẽ, không bấm). Cùng `SeenButtonLabel` nên ảnh giống nút thật.
    private func interactiveWidget(_ summary: JobSummary, layout: JobSummaryWidgetLayout, seenFailureID: String?) -> some View {
        JobSummaryWidgetView(summary: summary, layout: layout, seenFailureID: seenFailureID) { _ in
            Button {} label: { SeenButtonLabel(layout: layout) }
                .buttonStyle(.plain)
        }
    }

    // MARK: - Vẽ

    private func render(_ summary: JobSummary?, layout: JobSummaryWidgetLayout, name: String) throws {
        try renderView(JobSummaryWidgetView(summary: summary, layout: layout), layout: layout, name: name)
    }

    private func renderView(_ content: some View, layout: JobSummaryWidgetLayout, name: String) throws {
        let picture = try renderImage(ofView: content, layout: layout)
        let png = try #require(picture.pngData())
        #expect(!png.isEmpty)

        // Giống `snapshot()` của UI test: CI đặt SCREENSHOT_DIR qua TEST_RUNNER_SCREENSHOT_DIR.
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func renderImage(of summary: JobSummary?, layout: JobSummaryWidgetLayout) throws -> UIImage {
        try renderImage(ofView: JobSummaryWidgetView(summary: summary, layout: layout), layout: layout)
    }

    private func renderImage(ofView content: some View, layout: JobSummaryWidgetLayout) throws -> UIImage {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let widget = content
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
