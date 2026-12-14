import Foundation

/// Thông tin về môi trường app đang chạy.
enum AppEnvironment {
    /// UI test mở app với tham số "-ui-testing" (xem CIAppUITests/Support/UITestCase.swift).
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
}
