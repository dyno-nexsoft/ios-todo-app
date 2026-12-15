import CIModels
import CIWidgetUI
import SwiftUI
import Testing
import UIKit
@testable import CIApp

/// Vẽ Live Activity thành ảnh PNG (23-live-activity.png, 24-dynamic-island.png) để xem giao diện trên CI.
///
/// UI test không chụp được màn hình khoá một cách ổn định, nên giống WidgetSnapshotTests (Bài 11),
/// ở đây vẽ thẳng view của Live Activity (module CIWidgetUI, cùng view widget
/// extension dùng) bằng `ImageRenderer`. Phần riêng của hệ thống được làm lại gần giống: thẻ bo góc
/// trên hình nền màn hình khoá, và "viên thuốc" đen của Dynamic Island ở dạng mở rộng.
///
/// Chỉ chạy trên CI macOS (CIAppTests chỉ chạy trong Xcode, không thuộc package CIKit: SwiftUI và UIKit không có trên Windows).
@MainActor
struct LiveActivitySnapshotTests {
    private let attributes = BuildActivityAttributes(jobID: "j-demo-111", runNumber: 111, jobName: "Build ứng dụng")

    /// Job đang chạy được 1 phút 35 giây. Đồng hồ (`Text(timerInterval:)`) đếm theo giờ thật lúc vẽ,
    /// nên mốc bắt đầu tính từ bây giờ.
    private var running: BuildActivityAttributes.ContentState {
        .init(phase: .running, lastLine: "Compiling NotesKit (iPhone)",
              startedAt: .now.addingTimeInterval(-95), finishedAt: nil)
    }

    @Test func rendersLockScreen() throws {
        let view = BuildActivityLockScreenView(attributes: attributes, state: running)
            .padding(16)
            .frame(width: 364)
            .background(Color.white.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(24)
            // "Hình nền" màn hình khoá
            .background(LinearGradient(colors: [Color(red: 0.20, green: 0.25, blue: 0.45),
                                                Color(red: 0.45, green: 0.30, blue: 0.55)],
                                       startPoint: .top, endPoint: .bottom))
        try render(view, colorScheme: .light, name: "23-live-activity")
    }

    @Test func rendersExpandedDynamicIsland() throws {
        let state = running
        func region(_ region: BuildActivityIslandRegion.Region) -> BuildActivityIslandRegion {
            BuildActivityIslandRegion(region: region, attributes: attributes, state: state)
        }
        // Bố cục gần giống DynamicIsland mở rộng: trái, giữa, phải ở hàng trên, vùng dưới trải hết bề ngang
        let view = VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                region(.leading)
                Spacer(minLength: 0)
                region(.center)
                Spacer(minLength: 0)
                region(.trailing)
            }
            region(.bottom)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(width: 371)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        .padding(24)
        .background(Color(red: 0.90, green: 0.92, blue: 0.96))
        try render(view, colorScheme: .dark, name: "24-dynamic-island")
    }

    /// Mọi trạng thái đều vẽ được: chưa chạy (không có đồng hồ), đã xong (đồng hồ đứng yên ở tổng thời
    /// gian chạy), và lúc bản cập nhật đã "cũ" (dòng nhắc mở app).
    @Test(arguments: [BuildActivityPhase.queued, .succeeded, .failed, .cancelled])
    func rendersEveryPhase(phase: BuildActivityPhase) throws {
        let start = Date(timeIntervalSince1970: 1_800_005_965)
        let state = BuildActivityAttributes.ContentState(
            phase: phase, lastLine: nil,
            startedAt: phase == .queued ? nil : start,
            finishedAt: phase.isFinished ? start.addingTimeInterval(95) : nil
        )
        let picture = try renderImage(BuildActivityLockScreenView(attributes: attributes, state: state, isStale: true)
            .padding(16)
            .frame(width: 364), colorScheme: .light)
        #expect(picture.size.width > 0)
    }

    // MARK: - Vẽ

    private func render(_ view: some View, colorScheme: ColorScheme, name: String) throws {
        let picture = try renderImage(view, colorScheme: colorScheme)
        let png = try #require(picture.pngData())
        #expect(!png.isEmpty)

        // Giống `snapshot()` của UI test: CI đặt SCREENSHOT_DIR qua TEST_RUNNER_SCREENSHOT_DIR.
        guard let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty else { return }
        let folder = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func renderImage(_ view: some View, colorScheme: ColorScheme) throws -> UIImage {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let content = view
            // Tiếng Việt và giờ UTC cố định, giống ảnh widget
            .environment(\.locale, Locale(identifier: "vi_VN"))
            .environment(\.timeZone, utc)
            .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        return try #require(renderer.uiImage, "ImageRenderer không vẽ được Live Activity")
    }
}
