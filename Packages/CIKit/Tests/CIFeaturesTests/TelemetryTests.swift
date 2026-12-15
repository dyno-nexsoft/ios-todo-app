import Foundation
import Testing
@testable import CIFeatures
@testable import CINetworking
@testable import CIShared

// Bài 20: lớp trừu tượng của Firebase (Analytics, Crashlytics, Remote Config) và các chỗ app dùng nó.
// Chạy được cả trên Windows (`swift test`): không file nào ở đây import Firebase. Bản Firebase thật
// (FirebaseTelemetry.swift) chỉ chạy được trên iPhone/Simulator có file cấu hình, xem docs/bai-20-firebase.md.

// MARK: - Bản giả ghi lại những gì app gửi

/// Ghi lại sự kiện, breadcrumb và lỗi non-fatal thay vì gửi lên Firebase.
/// `@unchecked Sendable` + khoá: protocol yêu cầu Sendable, còn bản giả có mảng thay đổi được.
final class RecordingTelemetry: AnalyticsTracking, CrashReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var storedEvents: [AnalyticsEvent] = []
    private var storedLogs: [String] = []
    private var storedReports: [NonFatalReport] = []
    private var storedCollection: [Bool] = []

    var events: [AnalyticsEvent] { locked { storedEvents } }
    var logs: [String] { locked { storedLogs } }
    var reports: [NonFatalReport] { locked { storedReports } }
    var collectionChanges: [Bool] { locked { storedCollection } }

    /// `Telemetry` dùng bản giả này cho cả Analytics lẫn Crashlytics.
    var telemetry: Telemetry {
        Telemetry(analytics: self, crashes: self, isFirebaseEnabled: true)
    }

    func track(_ event: AnalyticsEvent) { locked { storedEvents.append(event) } }
    func log(_ message: String) { locked { storedLogs.append(message) } }
    func record(_ report: NonFatalReport) { locked { storedReports.append(report) } }
    func setCollectionEnabled(_ enabled: Bool) { locked { storedCollection.append(enabled) } }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

// MARK: - Analytics

struct AnalyticsEventTests {
    static let allEvents: [AnalyticsEvent] = AppTab.allCases.map { .tabOpened($0) }
        + [.buildStarted, .serverConnected(.demo), .serverConnected(.server)]

    @Test func namesAndParameters() {
        #expect(AnalyticsEvent.tabOpened(.build).name == "tab_opened")
        #expect(AnalyticsEvent.tabOpened(.build).parameters == ["tab": "build"])
        #expect(AnalyticsEvent.buildStarted.name == "build_started")
        #expect(AnalyticsEvent.buildStarted.parameters.isEmpty)
        #expect(AnalyticsEvent.serverConnected(.server).parameters == ["kind": "server"])
    }

    /// Quy định của Firebase: tên sự kiện và tham số gồm chữ, số, "_", bắt đầu bằng chữ, tối đa 40 ký tự,
    /// không bắt đầu bằng tiền tố dành riêng. Sai quy định thì Analytics bỏ sự kiện mà không báo lỗi.
    @Test(arguments: allEvents)
    func followsFirebaseNamingRules(_ event: AnalyticsEvent) {
        for name in [event.name] + Array(event.parameters.keys) {
            #expect(name.count <= 40, "\(name)")
            #expect(name.first?.isLetter == true, "\(name)")
            #expect(name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }, "\(name)")
            for prefix in ["firebase_", "google_", "ga_"] {
                #expect(!name.hasPrefix(prefix), "\(name)")
            }
        }
        // Giá trị tham số: tối đa 100 ký tự (quy định của Analytics)
        #expect(event.parameters.values.allSatisfy { $0.count <= 100 })
    }

    @Test func breadcrumbListsParametersInOrder() {
        #expect(AnalyticsEvent.tabOpened(.jobs).breadcrumb == "tab_opened tab=jobs")
        #expect(AnalyticsEvent.buildStarted.breadcrumb == "build_started")
    }

    @Test func trackSendsEventAndBreadcrumb() {
        let recorder = RecordingTelemetry()
        recorder.telemetry.track(.serverConnected(.demo))
        #expect(recorder.events == [.serverConnected(.demo)])
        #expect(recorder.logs == ["server_connected kind=demo"])
    }

    @Test func collectionSwitchReachesBothServices() {
        let analytics = RecordingTelemetry()
        let crashes = RecordingTelemetry()
        let telemetry = Telemetry(analytics: analytics, crashes: crashes, isFirebaseEnabled: true)
        telemetry.setCollectionEnabled(false)
        #expect(analytics.collectionChanges == [false])
        #expect(crashes.collectionChanges == [false])
    }

    @Test func disabledTelemetryDoesNothing() {
        // Chỉ cần không crash: bản không làm gì dùng khi thiếu Firebase, UI test, Preview
        Telemetry.disabled.track(.buildStarted)
        Telemetry.disabled.record(NonFatalReport(CIError.missingAPIKey, context: "test", consecutiveFailures: 1))
        #expect(!Telemetry.disabled.isFirebaseEnabled)
    }
}

// MARK: - Crashlytics: lỗi non-fatal

struct NonFatalReportTests {
    @Test func dropsServerAddressFromURLError() {
        let error = URLError(.timedOut, userInfo: [NSURLErrorFailingURLStringErrorKey: "https://ci.example.test:8443/api/jobs"])
        let report = NonFatalReport(error, context: NonFatalReport.Context.jobList, consecutiveFailures: 3)
        #expect(report.domain == NSURLErrorDomain)
        #expect(report.code == URLError.timedOut.rawValue)
        // Lỗi gửi đi chỉ còn hai khoá do app đặt, không còn địa chỉ máy chủ
        let userInfo = report.nsError.userInfo
        #expect(Set(userInfo.keys) == ["context", "consecutive_failures"])
        #expect(userInfo["context"] as? String == "job_list")
        #expect(userInfo["consecutive_failures"] as? Int == 3)
    }

    @Test func appErrorsKeepKindButNotMessage() {
        let transport = NonFatalReport(CIError.transport("Could not connect to ci.example.test"),
                                       context: "test", consecutiveFailures: 1)
        #expect(transport.domain == "CIError.transport")
        #expect(transport.code == 0)
        #expect(!"\(transport)".contains("example"))

        let server = NonFatalReport(CIError.server(status: 503, code: "busy", message: "Máy chủ bận"),
                                    context: "test", consecutiveFailures: 1)
        #expect(server.domain == "CIError.server")
        #expect(server.code == 503)
        #expect(server.nsError.domain == "CIError.server")
        #expect(server.nsError.code == 503)

        let certificate = NonFatalReport(CIError.untrustedCertificate(fingerprint: "AA:BB"),
                                         context: "test", consecutiveFailures: 1)
        #expect(certificate.domain == "CIError.untrustedCertificate")
        #expect(!"\(certificate)".contains("AA:BB"))
    }
}

struct FailureStreakTests {
    @Test func reportsOnceWhenReachingThreshold() {
        var streak = FailureStreak(threshold: 3)
        var results: [Bool] = []
        for _ in 0..<5 {
            results.append(streak.recordFailure())
        }
        // Báo đúng lần thứ 3, các lần sau trong cùng chuỗi lỗi thì không
        #expect(results == [false, false, true, false, false])
        #expect(streak.count == 5)
    }

    @Test func successStartsOver() {
        var streak = FailureStreak(threshold: 2)
        _ = streak.recordFailure()
        streak.recordSuccess()
        #expect(streak.count == 0)
        let first = streak.recordFailure()
        let second = streak.recordFailure()
        #expect(!first)
        #expect(second)
    }

    @Test func thresholdIsAtLeastOne() {
        var streak = FailureStreak(threshold: 0)
        let reported = streak.recordFailure()
        #expect(reported)
    }
}

// MARK: - Bật hay tắt

struct TelemetrySetupTests {
    @Test func firebaseOnlyWithConfigFileAndNotTesting() {
        #expect(TelemetrySetup.decide(hasConfigFile: true, isUITesting: false, isUnitTestHost: false) == .firebase)
        #expect(TelemetrySetup.decide(hasConfigFile: false, isUITesting: false, isUnitTestHost: false)
            == .off(.missingConfigFile))
        // Máy CI có file cấu hình (từ GitHub Secret), nhưng khi test thì vẫn tắt
        #expect(TelemetrySetup.decide(hasConfigFile: true, isUITesting: true, isUnitTestHost: false) == .off(.uiTesting))
        #expect(TelemetrySetup.decide(hasConfigFile: true, isUITesting: false, isUnitTestHost: true)
            == .off(.unitTesting))
        #expect(TelemetrySetup.decide(hasConfigFile: false, isUITesting: true, isUnitTestHost: false) == .off(.uiTesting))
    }

    @Test func detectsUnitTestHost() {
        #expect(TelemetrySetup.isUnitTestHost(environment: ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"]))
        #expect(TelemetrySetup.isUnitTestHost(environment: ["XCTestSessionIdentifier": "ABC"]))
        #expect(!TelemetrySetup.isUnitTestHost(environment: ["HOME": "/Users/test", "SIMULATOR_UDID": "X"]))
    }

    /// Chưa bật công tắc thì không gửi gì (đồng ý trước, Guideline 5.1.1).
    @Test func consentDefaultsToOffAndFollowsSwitch() throws {
        let suite = "TelemetryConsentTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(!TelemetryConsent.isGranted(in: defaults))
        defaults.set(true, forKey: TelemetryConsent.enabledKey)
        #expect(TelemetryConsent.isGranted(in: defaults))
        defaults.set(false, forKey: TelemetryConsent.enabledKey)
        #expect(!TelemetryConsent.isGranted(in: defaults))
    }
}

// MARK: - Remote Config

struct FeatureFlagValuesTests {
    @Test func defaultsWhenServerHasNothing() {
        let values = FeatureFlagValues { _ in nil }
        #expect(values == .defaults)
        #expect(values.statsEnabled)
        #expect(values.jobRefreshSeconds == 5)
        #expect(values.jobRefreshInterval == .seconds(5))
    }

    @Test func readsServerValues() {
        let remote = [FeatureFlagValues.Key.statsEnabled: "false", FeatureFlagValues.Key.jobRefreshSeconds: "15"]
        let values = FeatureFlagValues { remote[$0] }
        #expect(!values.statsEnabled)
        #expect(values.jobRefreshSeconds == 15)
    }

    @Test func keepsDefaultsForUnreadableValues() {
        let remote = [FeatureFlagValues.Key.statsEnabled: "maybe", FeatureFlagValues.Key.jobRefreshSeconds: "abc"]
        #expect(FeatureFlagValues { remote[$0] } == .defaults)
    }

    @Test(arguments: [("0", 2), ("1", 2), (" 30 ", 30), ("3600", 60), ("-5", 2)])
    func clampsRefreshInterval(text: String, expected: Int) {
        let values = FeatureFlagValues { $0 == FeatureFlagValues.Key.jobRefreshSeconds ? text : nil }
        #expect(values.jobRefreshSeconds == expected)
    }

    @Test func booleanSpellings() {
        for text in ["true", "TRUE", "1", "yes", " on "] {
            #expect(FeatureFlagValues.bool(from: text) == true, "\(text)")
        }
        for text in ["false", "False", "0", "no", "off"] {
            #expect(FeatureFlagValues.bool(from: text) == false, "\(text)")
        }
        #expect(FeatureFlagValues.bool(from: "") == nil)
    }
}

/// Remote Config giả: `pending` là giá trị trên "máy chủ", `refresh()` kích hoạt nó.
@MainActor
final class FakeFeatureFlags: FeatureFlags {
    var active: [String: String] = [:]
    var pending: [String: String] = [:]
    private(set) var refreshCount = 0

    func remoteValue(forKey key: String) -> String? { active[key] }

    func refresh() async {
        refreshCount += 1
        active = pending
    }
}

@MainActor
struct FeatureFlagStoreTests {
    @Test func startsWithActivatedValuesThenRefreshes() async {
        let source = FakeFeatureFlags()
        // Giá trị đã kích hoạt từ lần mở app trước
        source.active = [FeatureFlagValues.Key.jobRefreshSeconds: "10"]
        source.pending = [FeatureFlagValues.Key.statsEnabled: "false"]

        let store = FeatureFlagStore(source: source)
        #expect(store.values.jobRefreshSeconds == 10)
        #expect(store.values.statsEnabled)

        await store.refresh()
        #expect(source.refreshCount == 1)
        #expect(!store.values.statsEnabled)
        // Máy chủ bỏ tham số job_refresh_seconds: về mặc định
        #expect(store.values.jobRefreshSeconds == 5)
    }

    @Test func withoutFirebaseKeepsDefaults() async {
        let store = FeatureFlagStore(source: DefaultFeatureFlags())
        await store.refresh()
        #expect(store.values == .defaults)
    }
}

// MARK: - Chỗ app dùng

@MainActor
struct TelemetryUsageTests {
    @Test func startingBuildIsTracked() async {
        let recorder = RecordingTelemetry()
        let model = BuildViewModel(api: DemoCIServer(), telemetry: recorder.telemetry)
        await model.loadForm()
        await model.submit()
        #expect(model.createdJob != nil)
        #expect(recorder.events == [.buildStarted])
    }

    @Test func failedBuildIsNotTracked() async {
        let recorder = RecordingTelemetry()
        let model = BuildViewModel(api: UnconfiguredCIAPI(), telemetry: recorder.telemetry)
        await model.submit()
        #expect(model.errorMessage != nil)
        #expect(recorder.events.isEmpty)
    }

    @Test func repeatedJobListFailureIsReportedOnce() async {
        let recorder = RecordingTelemetry()
        let model = JobsViewModel(api: UnconfiguredCIAPI(), telemetry: recorder.telemetry)
        await model.load()
        await model.refreshHead()
        #expect(recorder.reports.isEmpty)   // hai lần lỗi: chưa báo

        await model.refreshHead()
        await model.refreshHead()
        await model.load()
        #expect(recorder.reports.count == 1)   // lần thứ 3 báo, các lần sau thì không
        let report = recorder.reports[0]
        #expect(report.context == NonFatalReport.Context.jobList)
        #expect(report.domain == "CIError.noServerConfigured")
        #expect(report.consecutiveFailures == 3)
    }

    @Test func successfulLoadDoesNotReport() async {
        let recorder = RecordingTelemetry()
        let model = JobsViewModel(api: DemoCIServer(), telemetry: recorder.telemetry)
        await model.load()
        await model.refreshHead()
        #expect(model.errorMessage == nil)
        #expect(model.failureStreak.count == 0)
        #expect(recorder.reports.isEmpty)
    }
}
