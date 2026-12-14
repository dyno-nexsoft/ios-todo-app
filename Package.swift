// swift-tools-version: 6.0
//
// Package này CHỈ để chạy unit test phần logic của app bằng `swift test` trên Windows/Linux
// (không cần Mac), xem docs/test-tren-windows.md. App iOS vẫn build bằng CIApp.xcodeproj
// sinh từ project.yml; XcodeGen lấy nguồn theo thư mục nên không đọc file này.
//
// Không di chuyển file: target liệt kê từng file/thư mục logic không phụ thuộc SwiftUI, UIKit,
// Security/Keychain, LocalAuthentication, SwiftData, Charts, Firebase, FoundationModels hay `LocalizedStringResource`. Thêm file logic mới thì thêm vào đây.
import Foundation
import PackageDescription

/// Mọi thứ ở thư mục gốc trừ CIApp/ và SwiftPMShims/ (CIAppTests, docs, project.yml, cả các thư mục
/// tạm như ci-artifacts/ chỉ có trên máy bạn). Đọc từ đĩa vì `exclude` cảnh báo khi đường dẫn
/// không tồn tại. Tên bắt đầu bằng "." (.git, .build…) SwiftPM đã tự bỏ qua.
let rootItemsOutsideApp = ((try? FileManager.default.contentsOfDirectory(atPath: Context.packageDirectory)) ?? [])
    .filter { !$0.hasPrefix(".") && !["CIApp", "SwiftPMShims", "Package.swift", "Package.resolved"].contains($0) }
    .sorted()

let package = Package(
    name: "CIApp",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        // Tên `CIApp` trùng module của app, để test dùng chung `@testable import CIApp`.
        .target(
            name: "CIApp",
            path: ".",
            // `path: "."` để lấy được cả SwiftPMShims/ ở ngoài thư mục CIApp/. Mọi file khác phải
            // nằm trong `exclude` (SwiftPM coi .xcstrings/.xcassets là tài nguyên và cảnh báo
            // "unhandled" với file lạ). Thêm file Swift mới vào app mà quên xếp loại thì
            // `swift build` cảnh báo: thêm vào `sources` (logic) hoặc `exclude` (chỉ có trên Apple).
            exclude: rootItemsOutsideApp + [
                "CIApp/Resources",
                // SwiftUI / UIKit
                "CIApp/App/AppAppearance.swift",
                "CIApp/App/AppEnvironment.swift",
                "CIApp/App/CIApp.swift",
                "CIApp/App/RootView.swift",
                "CIApp/DesignSystem",
                "CIApp/Features/Build/BuildView.swift",
                "CIApp/Features/JobDetail/JobDetailView.swift",
                "CIApp/Features/JobDetail/JobLoaderView.swift",
                "CIApp/Features/JobDetail/LogView.swift",
                "CIApp/Features/Jobs/JobComponents.swift",
                "CIApp/Features/Jobs/JobsView.swift",
                "CIApp/Features/Onboarding/ConnectView.swift",
                "CIApp/Features/Onboarding/QRScannerView.swift",
                "CIApp/Features/Settings/SettingsView.swift",
                "CIApp/Features/Settings/TipSection.swift",
                "CIApp/Features/Status/StatusView.swift",
                // Swift Charts (Bài 16)
                "CIApp/Features/Status/BuildStatsSection.swift",
                "CIApp/Lock/LockScreen.swift",
                "CIApp/WidgetShared/JobSummaryWidgetView.swift",
                "CIApp/WidgetShared/BuildActivityViews.swift",
                // ActivityKit (Live Activity, Bài 14)
                "CIApp/WidgetShared/BuildActivity+ActivityKit.swift",
                "CIApp/LiveActivity/LiveBuildActivities.swift",
                // WidgetKit, AppIntents
                "CIApp/Widget/WidgetSummaryPublisher.swift",
                "CIApp/Intents/CIAppIntents.swift",
                // Keychain (module Security); ServerStore lưu API key bằng Keychain nên cũng loại
                "CIApp/App/ServerStore.swift",
                "CIApp/Networking/KeychainStore.swift",
                // LocalAuthentication (Face ID)
                "CIApp/Lock/BiometricAuthenticator.swift",
                // Vision + ImageIO (đọc mã QR trong ảnh)
                "CIApp/Features/Onboarding/QRImageReader.swift",
                // UserNotifications
                "CIApp/Notifications/JobNotifier.swift",
                // Security + CryptoKit + os: thay bằng SwiftPMShims/TrustDelegate.swift
                "CIApp/Networking/TrustDelegate.swift",
                // LocalizedStringResource
                "CIApp/Models/JobState+Title.swift",
                // StoreKit
                "CIApp/Tips/TipStore.swift",
                // SwiftData
                "CIApp/Offline/SwiftDataOfflineStore.swift",
                // CoreTransferable (chia sẻ log thành file, Bài 17)
                "CIApp/Features/JobDetail/LogExport+Transferable.swift",
                // SwiftUI: SensoryFeedback, Animation, ContentTransition (Bài 19)
                "CIApp/Feedback/Feedback+SwiftUI.swift",
                // BackgroundTasks + UIKit (làm mới nền, Bài 23)
                "CIApp/Background/AppRefresh.swift",
                // Core Spotlight (Bài 23)
                "CIApp/Spotlight/CoreSpotlightIndex.swift",
                // Firebase iOS SDK (Bài 20): chỉ có trên Apple. Lớp trừu tượng ở Telemetry.swift, FeatureFlags.swift
                "CIApp/Telemetry/FirebaseTelemetry.swift",
                // SwiftUI: EnvironmentKey cho Telemetry và cờ Remote Config (Bài 20)
                "CIApp/Telemetry/Telemetry+Environment.swift",
                // Foundation Models (Bài 24) và mục AI trên màn chi tiết job (SwiftUI)
                "CIApp/AI/FoundationModelsLogSummarizer.swift",
                "CIApp/Features/JobDetail/AISummarySection.swift",
            ],
            sources: [
                "CIApp/AI/FakeLogSummarizer.swift",
                "CIApp/AI/LogSummary.swift",
                "CIApp/AI/LogSummaryViewModel.swift",
                "CIApp/App/AppConfig.swift",
                "CIApp/App/AppInfo.swift",
                "CIApp/App/AppRouter.swift",
                "CIApp/App/ReadableWidth.swift",
                "CIApp/Background/BackgroundRefresh.swift",
                "CIApp/Demo/DemoCIServer.swift",
                "CIApp/Feedback/FeedbackRules.swift",
                "CIApp/Features/Build/BuildViewModel.swift",
                "CIApp/Features/JobDetail/JobDetailViewModel.swift",
                "CIApp/Features/JobDetail/LogExport.swift",
                "CIApp/Features/JobDetail/LogViewModel.swift",
                "CIApp/Features/Jobs/JobFormat.swift",
                "CIApp/Features/Jobs/JobSearch.swift",
                "CIApp/Features/Jobs/JobsViewModel.swift",
                "CIApp/Features/Onboarding/ServerQRCode.swift",
                "CIApp/Features/Status/BuildStats.swift",
                "CIApp/Features/Status/StatusViewModel.swift",
                "CIApp/Lock/AppLock.swift",
                "CIApp/LiveActivity/BuildActivityWatcher.swift",
                "CIApp/Intents/IntentLogic.swift",
                "CIApp/Models/BuildForm.swift",
                "CIApp/Models/Job.swift",
                "CIApp/Models/JobList.swift",
                "CIApp/Models/LogBuffer.swift",
                "CIApp/Models/ServerInfo.swift",
                "CIApp/Networking/CIAPI.swift",
                "CIApp/Networking/CIDate.swift",
                "CIApp/Networking/HTTPCIClient.swift",
                "CIApp/Networking/JSONValue.swift",
                "CIApp/Networking/LogText.swift",
                "CIApp/Networking/ServerAddress.swift",
                "CIApp/Networking/TrustDelegate+Fingerprint.swift",
                "CIApp/Notifications/JobWatcher.swift",
                "CIApp/Notifications/SeenJobs.swift",
                "CIApp/Offline/OfflineCachePolicy.swift",
                "CIApp/Offline/OfflineStore.swift",
                "CIApp/Shared",
                "CIApp/Spotlight/JobSpotlight.swift",
                "CIApp/Telemetry/FeatureFlags.swift",
                "CIApp/Telemetry/Telemetry.swift",
                "CIApp/Widget/JobSummaryPublishing.swift",
                "CIApp/WidgetShared/BuildActivity.swift",
                "CIApp/WidgetShared/JobSummary.swift",
                "CIApp/WidgetShared/JobSummaryStore.swift",
                "CIApp/Tips/TipState.swift",
                // Thay thế những phần chỉ có trên nền tảng Apple (xem chú thích trong từng file).
                "SwiftPMShims",
            ]),
        .testTarget(
            name: "CIAppTests",
            dependencies: ["CIApp"],
            path: "CIAppTests",
            // Chỉ chạy trên CI macOS: AppShellTests (SwiftUI, Keychain, Info.plist của app),
            // LocalizationTests (String Catalog build vào app), WidgetSnapshotTests (SwiftUI vẽ ảnh widget),
            // QRImageReaderTests (Core Image, Vision), TipStoreKitTests (StoreKitTest),
            // LiveActivitySnapshotTests (SwiftUI vẽ ảnh Live Activity), OfflineSwiftDataTests (SwiftData)
            // IPadInfoPlistTests, BackgroundInfoPlistTests (Info.plist của app đã build) và
            // SpotlightActivityTests (Core Spotlight), PrivacyManifestBundleTests (Privacy Manifest trong app
            // đã build). File test mới tự được chạy ở đây.
            exclude: ["AppShellTests.swift", "LocalizationTests.swift", "WidgetSnapshotTests.swift",
                      "QRImageReaderTests.swift", "TipStoreKitTests.swift", "LiveActivitySnapshotTests.swift",
                      "OfflineSwiftDataTests.swift", "IPadInfoPlistTests.swift", "BackgroundInfoPlistTests.swift",
                      "SpotlightActivityTests.swift", "PrivacyManifestBundleTests.swift"]),
    ])
