import Foundation
import Testing
@testable import CIApp

// MARK: - Form build dựng từ OpenAPI

struct BuildFormTests {
    private func demoFields() throws -> [FormField] {
        try BuildForm.fields(fromOpenAPI: Data(DemoCIServer.openAPI.utf8))
    }

    @Test func readsFieldsInStableOrder() throws {
        let fields = try demoFields()
        #expect(fields.map(\.id) == [
            "app", "backend",                               // bắt buộc
            "environment", "platform", "runs_on",            // chọn
            "release_notes", "build_number", "tickets",     // chữ, số, danh sách
            "skip_distribution",                            // bật/tắt
        ])
        #expect(fields.first?.isRequired == true)
        #expect(fields.first { $0.id == "platform" }?.kind == .choice(["android", "ios", "android,ios"]))
        #expect(fields.first { $0.id == "tickets" }?.kind == .list)
    }

    @Test func prefillsDefaultsAndExamples() throws {
        let values = BuildFormValues(fields: try demoFields())
        #expect(values.text["app"] == "develop")              // từ "example"
        #expect(values.text["platform"] == "android,ios")     // từ "default"
        #expect(values.text["runs_on"] == "")
        #expect(values.flags["skip_distribution"] == false)
    }

    @Test func buildsParametersSkippingEmptyFields() throws {
        let fields = try demoFields()
        var values = BuildFormValues(fields: fields)
        values.text["tickets"] = "bug-1, task-2,"
        values.text["build_number"] = "42"
        values.flags["skip_distribution"] = true

        let parameters = try BuildForm.parameters(fields: fields, values: values)

        #expect(parameters == [
            "app": .string("develop"),
            "backend": .string("develop"),
            "environment": .string("dev"),
            "platform": .string("android,ios"),
            "tickets": .array([.string("bug-1"), .string("task-2")]),
            "build_number": .number(42),
            "skip_distribution": .bool(true),
        ])
    }

    @Test func requiresMandatoryFields() throws {
        let fields = try demoFields()
        var values = BuildFormValues(fields: fields)
        values.text["app"] = "   "
        #expect(throws: BuildFormError.required("app")) {
            try BuildForm.parameters(fields: fields, values: values)
        }
    }

    @Test func rejectsNonIntegerNumbers() throws {
        let fields = try demoFields()
        var values = BuildFormValues(fields: fields)
        values.text["build_number"] = "4.2"
        #expect(throws: BuildFormError.notANumber("build_number")) {
            try BuildForm.parameters(fields: fields, values: values)
        }
    }

    /// Schema có thể nằm ở `components` và được trỏ tới bằng `$ref`.
    @Test func resolvesReferences() throws {
        let spec = """
        {"paths":{"/jobs/build":{"post":{"requestBody":{"content":{"application/json":{
          "schema":{"$ref":"#/components/schemas/Build"}}}}}}},
         "components":{"schemas":{"Build":{"type":"object","required":["repo"],
          "properties":{"repo":{"type":"string"}}}}}}
        """
        let fields = try BuildForm.fields(fromOpenAPI: Data(spec.utf8))
        #expect(fields.map(\.id) == ["repo"])
        #expect(fields.first?.isRequired == true)
    }

    @Test func failsWithoutBuildEndpoint() {
        #expect(throws: BuildFormError.missingSpec) {
            try BuildForm.fields(fromOpenAPI: Data(#"{"paths":{}}"#.utf8))
        }
    }
}

// MARK: - Hiển thị

struct JobFormatTests {
    @Test(arguments: [
        ("✅ Succeeded", "Succeeded"),
        ("🔍 Analyzing: found 3 error(s)", "Analyzing: found 3 error(s)"),
        ("▶ Building iOS", "Building iOS"),
        ("❌ Failed (exit 1)", "Failed (exit 1)"),
        ("42 tests passed", "42 tests passed"),     // chữ số không bị coi là emoji
        ("Đã xong", "Đã xong"),                      // chữ tiếng Việt giữ nguyên
        ("✅", "✅"),                                 // chỉ có ký hiệu thì giữ lại, không thành chuỗi rỗng
    ])
    func stripsLeadingStatusSymbol(input: String, expected: String) {
        #expect(JobFormat.withoutLeadingSymbol(input) == expected)
    }

    @Test func spokenIdentifierReplacesPunctuation() {
        #expect(spokenIdentifier("linh.pham") == "linh pham")
        #expect(spokenIdentifier("ci.build") == "ci build")
        #expect(spokenIdentifier("builder-2") == "builder 2")
    }
}

// MARK: - Gộp trang job

struct JobListTests {
    private func jobs(_ ids: [String]) -> [Job] {
        ids.map { Job(id: $0, state: .succeeded) }
    }

    @Test func keepsOlderPagesAfterRefresh() {
        // Đang hiển thị 5 job (đã cuộn tải thêm). Trang đầu mới có job "n" mới tinh ở trên cùng.
        let merged = JobList.merge(head: jobs(["n", "a", "b"]), into: jobs(["a", "b", "c", "d", "e"]))
        #expect(merged.jobs.map(\.id) == ["n", "a", "b", "c", "d", "e"])
        #expect(merged.keptTail)
    }

    @Test func replacesWhenHeadDoesNotOverlap() {
        let merged = JobList.merge(head: jobs(["x", "y"]), into: jobs(["a", "b"]))
        #expect(merged.jobs.map(\.id) == ["x", "y"])
        #expect(!merged.keptTail)
    }

    @Test func appendsPageWithoutDuplicates() {
        let result = JobList.appendPage(jobs(["c", "d", "e"]), to: jobs(["a", "b", "c"]))
        #expect(result.map(\.id) == ["a", "b", "c", "d", "e"])
    }
}

// MARK: - ViewModel với máy chủ giả lập

/// ViewModel nhận `any CIAPI` (Dependency Injection), nên test truyền `DemoCIServer` vào,
/// chạy nhanh, không cần mạng, và kết quả luôn giống nhau.
@MainActor
struct ViewModelTests {
    @Test func loadsFirstPageThenMore() async throws {
        let model = JobsViewModel(api: DemoCIServer(), pageSize: 30)
        await model.load()
        #expect(model.jobs.count == 30)
        #expect(model.nextCursor != nil)

        let last = try #require(model.jobs.last)
        await model.loadMoreIfNeeded(after: last)
        #expect(model.jobs.count == 48)
        #expect(model.nextCursor == nil)
        #expect(Set(model.jobs.map(\.id)).count == 48)   // không trùng
    }

    @Test func filtersByState() async {
        let model = JobsViewModel(api: DemoCIServer())
        model.filter = .failed
        await model.load()
        #expect(!model.jobs.isEmpty)
        #expect(model.jobs.allSatisfy { $0.state == .failed })
    }

    @Test func cancelsRunningJob() async throws {
        let server = DemoCIServer()
        let running = try await server.job(id: "j-demo-108")
        let model = JobDetailViewModel(api: server, job: running)
        #expect(model.canCancel)

        await model.perform(.cancel)

        #expect(model.job.state == .cancelled)
        #expect(!model.canCancel)
        #expect(model.canRetry)
    }

    @Test func retryCreatesNewQueuedJob() async throws {
        let server = DemoCIServer()
        let model = JobDetailViewModel(api: server, job: try await server.job(id: "j-demo-107"))

        await model.perform(.retry)

        let newJob = try #require(model.retriedJob)
        #expect(newJob.id != "j-demo-107")
        #expect(newJob.state == .queued)
        #expect(newJob.actionParams == model.job.actionParams)
    }

    @Test func showsServerErrorMessage() async throws {
        let server = DemoCIServer()
        let finished = try await server.job(id: "j-demo-106")
        let model = JobDetailViewModel(api: server, job: finished)

        await model.perform(.cancel)   // job đã xong → máy chủ trả 409

        #expect(model.errorMessage?.contains("already finished") == true)
    }

    @Test func startsBuildFromForm() async throws {
        let model = BuildViewModel(api: DemoCIServer())
        await model.loadForm()
        #expect(model.requiredFields.map(\.id) == ["app", "backend"])
        #expect(model.canSubmit)

        await model.submit()

        let job = try #require(model.createdJob)
        #expect(job.actionName == "ci.build")
        #expect(job.actionParams?["app"] == .string("develop"))
    }

    @Test func cannotSubmitWithoutRequiredField() async {
        let model = BuildViewModel(api: DemoCIServer())
        await model.loadForm()
        model.values.text["backend"] = ""
        #expect(!model.canSubmit)
    }

    @Test func logFollowsUntilFinished() async {
        let model = LogViewModel(api: DemoCIServer(), jobID: "j-demo-106", isFinished: true)
        await model.follow()   // job đã xong: đọc một lần rồi dừng
        #expect(model.buffer.lines.last == "✅ Succeeded")
        // Dòng có mã màu ANSI đã được làm sạch
        #expect(model.buffer.lines.contains("✔ No issues found! (ran in 18.2s)"))
        #expect(!model.buffer.text.contains("\u{1B}"))
    }

    @Test func statusLoadsInParallel() async {
        let model = StatusViewModel(api: DemoCIServer())
        await model.load()
        #expect(model.status?.running.map(\.id) == ["j-demo-108"])
        #expect(model.status?.queued.map(\.id) == ["j-demo-109"])
        #expect(model.health?.services?.count == 4)
    }
}
