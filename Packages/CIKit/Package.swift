// swift-tools-version: 6.0
//
// CIKit: package nội bộ của app (Bài 21, xem docs/chia-module.md). Code không phụ thuộc giao diện
// của app được chia thành các module nhỏ, mỗi module một việc. Module ở dưới không biết gì về
// module ở trên:
//
//     CIShared ← CIModels ← CINetworking ← CIFeatures
//                    ↑
//                CIWidgetUI (SwiftUI, chỉ nền tảng Apple)
//
//     CISnapshot (Bài 22): bộ so ảnh cho snapshot test, đứng riêng, chỉ test dùng (app không liên kết)
//
// Hai cách dùng package này:
// - Xcode: project.yml khai báo `packages: CIKit: path: Packages/CIKit`; app, widget extension và
//   UI test phụ thuộc vào từng product (module) ở dưới.
// - Windows/Linux: `swift test --package-path Packages/CIKit` chạy unit test phần logic, không cần Mac
//   (docs/test-tren-windows.md). SwiftUI không có trên Windows/Linux nên file của CIWidgetUI nằm
//   trong `#if canImport(SwiftUI)`: ở đó module này biên dịch thành rỗng.
import PackageDescription

let package = Package(
    name: "CIKit",
    // Trùng phiên bản iOS tối thiểu của app (project.yml). macOS chỉ để `swift test` chạy được trên Mac.
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        // Tên gọi, tham số khởi động, deep link, cấu hình: dùng chung cho app, widget và UI test.
        .library(name: "CIShared", targets: ["CIShared"]),
        // Dữ liệu: Job, JSONValue, bản tóm tắt cho widget, dữ liệu Live Activity…
        .library(name: "CIModels", targets: ["CIModels"]),
        // Nói chuyện với máy chủ CI: CIAPI, HTTPCIClient, máy chủ giả lập DemoCIServer.
        .library(name: "CINetworking", targets: ["CINetworking"]),
        // ViewModel và logic thuần của từng tính năng (không có View).
        .library(name: "CIFeatures", targets: ["CIFeatures"]),
        // Giao diện widget và Live Activity, dùng chung cho widget extension và app.
        .library(name: "CIWidgetUI", targets: ["CIWidgetUI"]),
        // Đọc/ghi PNG và so ảnh với ảnh mẫu (Bài 22). Chỉ CIAppTests dùng, không có trong app.
        .library(name: "CISnapshot", targets: ["CISnapshot"]),
    ],
    targets: [
        // Mỗi target lấy code trong Sources/<tên target>/, test trong Tests/<tên target>/ (mặc định của SwiftPM).
        .target(name: "CIShared"),
        .target(name: "CIModels", dependencies: ["CIShared"]),
        .target(name: "CINetworking", dependencies: ["CIModels", "CIShared"]),
        .target(name: "CIFeatures", dependencies: ["CINetworking", "CIModels", "CIShared"]),
        .target(name: "CIWidgetUI", dependencies: ["CIModels", "CIShared"]),
        // Chỉ Foundation, không phụ thuộc module nào: dùng được cho mọi view, test được trên Windows/Linux.
        .target(name: "CISnapshot"),

        // Mỗi module một target test: `swift test --filter CIModelsTests` chỉ build CIShared và CIModels.
        // Liệt kê đủ mọi module mà test `@testable import`, kể cả module đã có gián tiếp.
        .testTarget(name: "CISharedTests", dependencies: ["CIShared"]),
        .testTarget(name: "CIModelsTests", dependencies: ["CIModels", "CIShared"]),
        .testTarget(name: "CINetworkingTests", dependencies: ["CINetworking", "CIModels", "CIShared"]),
        .testTarget(name: "CIFeaturesTests", dependencies: ["CIFeatures", "CINetworking", "CIModels", "CIShared"]),
        // Privacy Manifest của app và widget (Bài 25): đọc file trong repo và quét code của CẢ app lẫn
        // các module ở trên (code của module được build vào app), nên không phụ thuộc module nào.
        .testTarget(name: "PrivacyManifestTests"),
        // Bộ so ảnh của snapshot test (Bài 22): ảnh nhỏ tự tạo, PNG và dữ liệu nén thật do zlib tạo ra.
        .testTarget(name: "CISnapshotTests", dependencies: ["CISnapshot"]),
        // Performance test (Bài 22): đo các đường nóng (lọc job, thống kê, đọc JSON, cắt log). Target
        // riêng để chạy hoặc bỏ qua cả nhóm: `swift test --filter CIPerformanceTests` / `--skip CIPerformanceTests`.
        .testTarget(name: "CIPerformanceTests", dependencies: ["CIFeatures", "CINetworking", "CIModels", "CIShared"]),
    ])
