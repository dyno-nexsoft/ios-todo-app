import Foundation
import Testing
@testable import CIModels
@testable import CINetworking

// MARK: - Địa chỉ máy chủ

struct ServerAddressTests {
    @Test(arguments: [
        ("ci.local", "https://ci.local/api/v1"),
        ("  ci.local/api/v1/  ", "https://ci.local/api/v1"),
        ("https://ci.local/api/v1/docs", "https://ci.local/api/v1"),
        ("http://192.168.1.5:8080", "http://192.168.1.5:8080/api/v1"),
        ("https://ci.example.com/custom/v2", "https://ci.example.com/custom/v2"),
    ])
    func normalizes(input: String, expected: String) {
        #expect(ServerAddress.normalize(input)?.absoluteString == expected)
    }

    @Test(arguments: ["", "   ", "a b", "https://"])
    func rejectsInvalid(input: String) {
        #expect(ServerAddress.normalize(input) == nil)
    }
}

// MARK: - Thời gian

struct JobDecodingTests {
    /// Câu trả lời mẫu theo cấu trúc của `GET /jobs`. Có thêm vài khoá app không dùng
    /// (`steps`, `artifacts`, `warnings`) để kiểm tra decoder bỏ qua chúng mà không lỗi.
    static let sample = """
    {"jobs":[{"id":"j-demo-324","state":"succeeded","command":"ci_scripts/archive.sh",
    "action_name":"xcode.archive","action_params":{"release_notes":"Fixes sync","build_number":2},
    "created_by":"CI Bot","promoted":false,
    "created_at":"2026-12-13T19:09:21.668286Z","started_at":"2026-12-13T19:09:26.368744Z",
    "finished_at":"2026-12-13T19:12:43.628594Z","exit_code":0,"last_line":"✅ Succeeded",
    "run_number":324,"machine":"runner-1","steps":[],"artifacts":{},
    "timed_out":false,"warnings":[]},
    {"id":"j-2","state":"paused"}],
    "next_cursor":"j-2"}
    """

    @Test func decodesJobPage() throws {
        let page = try CIDate.makeDecoder().decode(JobPage.self, from: Data(Self.sample.utf8))
        #expect(page.jobs.count == 2)
        #expect(page.nextCursor == "j-2")

        let job = page.jobs[0]
        #expect(job.state == .succeeded)
        #expect(job.actionName == "xcode.archive")
        #expect(job.runNumber == 324)
        #expect(job.exitCode == 0)
        #expect(job.lastLine == "✅ Succeeded")
        // Khoá trong action_params giữ nguyên snake_case (không bị đổi thành "releaseNotes")
        #expect(job.actionParams?["release_notes"] == .string("Fixes sync"))
        #expect(job.actionParams?["build_number"] == .number(2))
        let duration = try #require(job.duration())
        #expect(abs(duration - 197.26) < 0.01)
    }

    /// Trạng thái lạ (máy chủ mới thêm) không làm hỏng cả danh sách.
    @Test func keepsUnknownState() throws {
        let page = try CIDate.makeDecoder().decode(JobPage.self, from: Data(Self.sample.utf8))
        #expect(page.jobs[1].state == .unknown("paused"))
        #expect(page.jobs[1].state.isFinished == false)
        #expect(page.jobs[1].createdAt == nil)
    }

    @Test func decodesHealth() throws {
        let json = """
        {"ok":true,"version":"v1","app_version":"26.12.13","uptime_seconds":23679,
         "hostname":"ci.local","services":[{"id":"git","name":"Git","state":"up"},
         {"id":"ai","name":"AI","state":"down"}]}
        """
        let health = try CIDate.makeDecoder().decode(ServerHealth.self, from: Data(json.utf8))
        #expect(health.appVersion == "26.12.13")
        #expect(health.uptimeSeconds == 23_679)
        #expect(health.services?.map(\.isUp) == [true, false])
    }

    /// `/status` chỉ được mô tả là "object": phần tử lạ bị bỏ qua, không làm hỏng màn hình.
    @Test func decodesStatusLeniently() throws {
        let json = """
        {"running":[{"id":"j-1","state":"running"},{"oops":true}],"queued":[],"hostname":"x"}
        """
        let status = try CIDate.makeDecoder().decode(ServerStatus.self, from: Data(json.utf8))
        #expect(status.running.map(\.id) == ["j-1"])
        #expect(status.queued.isEmpty)
    }

    @Test func readsErrorEnvelope() {
        let body = Data(#"{"error":{"code":"job.unknown","message":"Job `x` not found."}}"#.utf8)
        let error = CIError.fromResponse(status: 404, body: body)
        #expect(error == .server(status: 404, code: "job.unknown", message: "Job `x` not found."))
    }

    @Test func fallsBackWhenErrorIsNotJSON() {
        let error = CIError.fromResponse(status: 502, body: Data("Bad Gateway".utf8))
        guard case .server(let status, let code, _) = error else {
            Issue.record("Sai loại lỗi: \(error)")
            return
        }
        #expect(status == 502)
        #expect(code == "http.502")
    }
}

struct TrustDelegateTests {
    @Test func formatsFingerprintLikeBrowsers() {
        #expect(TrustDelegate.formatFingerprint([0x0A, 0xFF, 0x00]) == "0A:FF:00")
    }
}
