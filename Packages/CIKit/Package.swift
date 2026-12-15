// swift-tools-version: 6.0
//
// CIKit: package nội bộ của app (Bài 21, xem docs/bai-21-chia-module.md). Code không phụ thuộc giao diện
// của app được chia thành các module nhỏ, mỗi module một việc. Module ở dưới không biết gì về
// module ở trên:
//
//     CIShared ← CIModels ← CINetworking ← CIFeatures
//                    ↑
//                CIWidgetUI (SwiftUI, chỉ nền tảng Apple)
//
//     CISnapshot (Bài 22): bộ so ảnh cho snapshot test, đứng riêng, chỉ test dùng (app không liên kết)
//
//     CIMacros ← CIShared (Bài 31): khai báo macro `#URL("…")`; phần cài đặt là target macro CIMacrosPlugin
//                (dùng swift-syntax), chạy trên máy build lúc biên dịch, không nằm trong app
//
// Hai cách dùng package này:
// - Xcode: project.yml khai báo `packages: CIKit: path: Packages/CIKit`; app, widget extension và
//   UI test phụ thuộc vào từng product (module) ở dưới.
// - Windows/Linux: `swift test --package-path Packages/CIKit` chạy unit test phần logic, không cần Mac
//   (docs/test-tren-windows.md). SwiftUI không có trên Windows/Linux nên file của CIWidgetUI nằm
//   trong `#if canImport(SwiftUI)`: ở đó module này biên dịch thành rỗng.
import CompilerPluginSupport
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
        // Macro `#URL("…")` (Bài 31). CIShared đã dùng nó; target nào ngoài package muốn gọi `#URL` trực tiếp
        // thì thêm product này vào project.yml (`- package: CIKit` / `product: CIMacros`).
        .library(name: "CIMacros", targets: ["CIMacros"]),
    ],
    // Thư viện bên ngoài duy nhất của package (Bài 31): swift-syntax, để viết macro. Chỉ target macro và test
    // của nó dùng; không có trong app. Ghim đúng một phiên bản như Firebase trong project.yml. Bản build sẵn
    // (prebuilt) của swift-syntax chỉ có cho vài cặp phiên bản swift-syntax + trình biên dịch: 603.0.2 có cho
    // Xcode 26.6; Swift 6.4.3 (Windows, Linux) chưa có nên SwiftPM tự build từ mã nguồn (docs/bai-31-swift-macro.md).
    // Nâng phiên bản: đổi số ở đây rồi chạy `swift package update` để cập nhật Package.resolved.
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax", exact: "603.0.2"),
    ],
    targets: [
        // Mỗi target lấy code trong Sources/<tên target>/, test trong Tests/<tên target>/ (mặc định của SwiftPM).
        .target(name: "CIShared", dependencies: ["CIMacros"]),
        .target(name: "CIModels", dependencies: ["CIShared"]),
        .target(name: "CINetworking", dependencies: ["CIModels", "CIShared"]),
        .target(name: "CIFeatures", dependencies: ["CINetworking", "CIModels", "CIShared"]),
        .target(name: "CIWidgetUI", dependencies: ["CIModels", "CIShared"]),
        // Chỉ Foundation, không phụ thuộc module nào: dùng được cho mọi view, test được trên Windows/Linux.
        .target(name: "CISnapshot"),
        // Macro (Bài 31, docs/bai-31-swift-macro.md), hai phần:
        // - CIMacrosPlugin: phần cài đặt, chạy thành tiến trình riêng trên máy build mỗi lần trình biên dịch
        //   gặp `#URL`. Luôn build cho máy build (macOS, Windows, Linux), kể cả khi app build cho iPhone.
        // - CIMacros: phần khai báo (`public macro URL`) mà code khác import. Không có code chạy trong app.
        .macro(
            name: "CIMacrosPlugin",
            dependencies: [
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            ]
        ),
        .target(name: "CIMacros", dependencies: ["CIMacrosPlugin"]),

        // Mỗi module một target test: `swift test --filter CIModelsTests` chỉ build CIShared và CIModels.
        // Liệt kê đủ mọi module mà test `@testable import`, kể cả module đã có gián tiếp.
        .testTarget(name: "CISharedTests", dependencies: ["CIShared", "CIMacros"]),
        .testTarget(name: "CIModelsTests", dependencies: ["CIModels", "CIShared"]),
        .testTarget(name: "CINetworkingTests", dependencies: ["CINetworking", "CIModels", "CIShared"]),
        .testTarget(name: "CIFeaturesTests", dependencies: ["CIFeatures", "CINetworking", "CIModels", "CIShared", "CIMacros"]),
        // Privacy Manifest của app và widget (Bài 25): đọc file trong repo và quét code của CẢ app lẫn
        // các module ở trên (code của module được build vào app), nên không phụ thuộc module nào.
        .testTarget(name: "PrivacyManifestTests"),
        // Bộ so ảnh của snapshot test (Bài 22): ảnh nhỏ tự tạo, PNG và dữ liệu nén thật do zlib tạo ra.
        .testTarget(name: "CISnapshotTests", dependencies: ["CISnapshot"]),
        // Performance test (Bài 22): đo các đường nóng (lọc job, thống kê, đọc JSON, cắt log). Target
        // riêng để chạy hoặc bỏ qua cả nhóm: `swift test --filter CIPerformanceTests` / `--skip CIPerformanceTests`.
        .testTarget(name: "CIPerformanceTests", dependencies: ["CIFeatures", "CINetworking", "CIModels", "CIShared"]),

        // Test của macro (Bài 31): mở rộng `#URL` trên chuỗi mẫu rồi so với code mong đợi và lỗi mong đợi
        // (`assertMacroExpansion`), bằng Swift Testing. Chỉ chạy bằng `swift test` (Windows, Linux): không có
        // trong scheme của Xcode vì target macro chỉ build cho máy build, không build cho iPhone Simulator.
        .testTarget(
            name: "CIMacrosTests",
            dependencies: [
                "CIMacrosPlugin",
                "CIMacros",
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
            ]
        ),
    ]
)
