import SwiftUI
import Testing
@testable import TodoApp

struct AppAppearanceTests {
    @Test func mapsToColorScheme() {
        #expect(AppAppearance.system.colorScheme == nil)
        #expect(AppAppearance.light.colorScheme == .light)
        #expect(AppAppearance.dark.colorScheme == .dark)
    }

    /// rawValue đã lưu trong UserDefaults của người dùng.
    /// Test này "khoá" chúng lại: lỡ đổi tên là CI báo đỏ ngay.
    @Test func rawValuesAreStable() {
        #expect(AppAppearance.allCases.map(\.rawValue) == ["system", "light", "dark"])
    }
}

struct AppInfoTests {
    @Test func formatsVersionAndBuild() {
        #expect(AppInfo.format(short: "1.2.0", build: "45") == "1.2.0 (45)")
    }

    @Test func handlesMissingValues() {
        #expect(AppInfo.format(short: nil, build: nil) == "? (?)")
    }

    @Test func readsVersionFromProjectSettings() {
        // MARKETING_VERSION và CURRENT_PROJECT_VERSION trong project.yml
        #expect(AppInfo.versionString() == "1.0.0 (1)")
    }
}

struct TodoStatsTests {
    @Test func emptyListHasZeroRate() {
        let stats = TodoStats(items: [])
        #expect(stats.total == 0)
        #expect(stats.pending == 0)
        #expect(stats.completionRate == 0)
    }

    @Test func countsDoneAndPending() {
        let stats = TodoStats(items: [
            TodoItem(title: "A", done: true),
            TodoItem(title: "B"),
            TodoItem(title: "C"),
            TodoItem(title: "D", done: true),
        ])
        #expect(stats.total == 4)
        #expect(stats.done == 2)
        #expect(stats.pending == 2)
        #expect(stats.completionRate == 0.5)
    }

    @Test func allDoneIsHundredPercent() {
        let stats = TodoStats(items: [TodoItem(title: "A", done: true)])
        #expect(stats.completionRate == 1)
    }
}
