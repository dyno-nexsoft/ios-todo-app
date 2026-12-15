import Foundation

/// Thông tin phiên bản app, đọc từ Info.plist.
/// MARKETING_VERSION → CFBundleShortVersionString (vd "1.0.0", người dùng thấy trên App Store)
/// CURRENT_PROJECT_VERSION → CFBundleVersion (số build, tăng mỗi lần upload)
public enum AppInfo {
    public static func versionString(bundle: Bundle = .main) -> String {
        let info = bundle.infoDictionary ?? [:]
        return format(
            short: info["CFBundleShortVersionString"] as? String,
            build: info["CFBundleVersion"] as? String
        )
    }

    public static func format(short: String?, build: String?) -> String {
        "\(short ?? "?") (\(build ?? "?"))"
    }
}
