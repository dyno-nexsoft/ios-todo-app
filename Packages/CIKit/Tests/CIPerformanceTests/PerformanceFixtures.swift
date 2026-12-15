import Foundation
@testable import CIModels

// Dữ liệu lớn cho performance test (Bài 22). Tạo bằng công thức cố định, không ngẫu nhiên: lần chạy
// nào, máy nào cũng đo trên đúng một bộ dữ liệu, nên các con số so sánh được với nhau.

enum PerformanceFixtures {
    /// Mốc thời gian cố định (14/12/2026 22:41 UTC), giống các test khác.
    static let now = Date(timeIntervalSince1970: 1_797_288_060)

    static let actions = ["xcode.build", "xcode.test", "xcode.archive", "xcode.analyze", "xcode.clean"]
    static let states: [JobState] = [.succeeded, .failed, .succeeded, .cancelled, .running, .queued, .succeeded]
    static let people = ["alex", "sam", "taylor", "CI Bot"]

    /// `count` job, mới nhất trước (như máy chủ trả về). Mỗi job cách nhau 3 phút, chạy 1–10 phút.
    ///
    /// Job thứ `index` có nhánh "feature/sync-…" khi `index` chia hết cho 3, còn lại "main". Tên
    /// action, trạng thái, người tạo lặp theo chu kỳ 5, 7, 4.
    static func jobs(count: Int) -> [Job] {
        (0..<count).map { index in
            let state = states[index % states.count]
            let createdAt = now.addingTimeInterval(-Double(index) * 180)
            let startedAt = state == .queued ? nil : createdAt.addingTimeInterval(5)
            let finishedAt = state.isFinished ? startedAt?.addingTimeInterval(Double(60 + index % 10 * 60)) : nil
            let branch = index % 3 == 0 ? "feature/sync-\(index % 40)" : "main"
            return Job(
                id: "j-perf-\(count - index)", state: state, command: "ci_scripts/run.sh",
                actionName: actions[index % actions.count],
                actionParams: ["branch": .string(branch), "platform": .string("iPhone")],
                createdBy: people[index % people.count], promoted: false,
                createdAt: createdAt, startedAt: startedAt, finishedAt: finishedAt,
                exitCode: state == .failed ? 65 : nil,
                lastLine: state == .failed ? "❌ Failed (exit 65)" : "▶ Building target \(index % 17)",
                runNumber: count - index, machine: "runner-\(index % 3 + 1)",
                failure: state == .failed ? "🧪 2 tests failed on the iPhone simulator." : nil
            )
        }
    }

    /// Trang JSON giống `GET /jobs` của máy chủ: khoá snake_case, thời gian ISO 8601 có 6 chữ số lẻ của giây.
    static func jobPageJSON(count: Int) -> Data {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        // "2026-12-14T22:41:00Z" → "2026-12-14T22:41:00.668286Z" (như máy chủ thật, xem CIDate.swift)
        func time(_ date: Date?) -> String {
            guard let date else { return "null" }
            return "\"" + formatter.string(from: date).replacingOccurrences(of: "Z", with: ".668286Z") + "\""
        }
        func text(_ value: String?) -> String {
            value.map { "\"\($0)\"" } ?? "null"
        }

        let objects = jobs(count: count).map { job in
            """
            {"id":"\(job.id)","state":"\(job.state.rawValue)","command":\(text(job.command)),\
            "action_name":\(text(job.actionName)),\
            "action_params":{"branch":\(text(job.actionParams?["branch"]?.stringValue)),"platform":"iPhone"},\
            "created_by":\(text(job.createdBy)),"promoted":false,\
            "created_at":\(time(job.createdAt)),"started_at":\(time(job.startedAt)),"finished_at":\(time(job.finishedAt)),\
            "exit_code":\(job.exitCode.map(String.init) ?? "null"),"last_line":\(text(job.lastLine)),\
            "run_number":\(job.runNumber.map(String.init) ?? "null"),"machine":\(text(job.machine)),\
            "failure":\(text(job.failure)),"timed_out":false}
            """
        }
        return Data(("{\"jobs\":[" + objects.joined(separator: ",") + "],\"next_cursor\":\"c-\(count)\"}").utf8)
    }

    /// `count` chuỗi thời gian như máy chủ gửi (6 chữ số lẻ của giây, múi giờ Z), cách nhau 3 phút.
    static func serverTimes(count: Int) -> [String] {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return (0..<count).map { index in
            formatter.string(from: now.addingTimeInterval(-Double(index) * 180))
                .replacingOccurrences(of: "Z", with: ".668286Z")
        }
    }

    /// Log dài `lineCount` dòng như log build thật: mã màu ANSI, dòng trống, thụt lề, lỗi ở cuối.
    static func longLog(lineCount: Int) -> String {
        var lines: [String] = []
        lines.reserveCapacity(lineCount)
        for index in 0..<(lineCount - 3) {
            switch index % 10 {
            case 0: lines.append("")
            case 1: lines.append("\u{1B}[1;34m▶ Compiling NotesKit (\(index) of \(lineCount))\u{1B}[0m")
            case 2: lines.append("    CompileSwift normal arm64 /Users/runner/work/App/Sources/File\(index).swift   ")
            default: lines.append("[\(index)] note: building target \(index % 23), configuration Debug")
            }
        }
        lines += ["\u{1B}[31merror: testSyncConflict() failed\u{1B}[0m",
                  "    XCTAssertEqual failed: (\"2\") is not equal to (\"3\")",
                  "** TEST FAILED **"]
        return lines.joined(separator: "\n")
    }
}
