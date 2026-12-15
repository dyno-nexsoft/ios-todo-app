import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking

// MARK: - Form build dựng từ OpenAPI

struct BuildFormTests {
    private func demoFields() throws -> [FormField] {
        try BuildForm.fields(fromOpenAPI: Data(DemoCIServer.openAPI.utf8))
    }

    @Test func readsFieldsInStableOrder() throws {
        let fields = try demoFields()
        #expect(fields.map(\.id) == [
            "branch",                                               // bắt buộc
            "configuration", "platform", "xcode",                   // chọn
            "release_notes", "build_number", "testflight_groups",   // chữ, số, danh sách
            "run_tests", "upload_testflight",                       // bật/tắt
        ])
        #expect(fields.first?.isRequired == true)
        #expect(fields.first { $0.id == "configuration" }?.kind == .choice(["Debug", "Release"]))
        #expect(fields.first { $0.id == "testflight_groups" }?.kind == .list)
    }

    @Test func prefillsDefaultsAndExamples() throws {
        let values = try BuildFormValues(fields: demoFields())
        #expect(values.text["branch"] == "main")              // từ "example"
        #expect(values.text["platform"] == "All platforms")   // từ "default"
        #expect(values.text["release_notes"] == "")
        #expect(values.flags["run_tests"] == true)
        #expect(values.flags["upload_testflight"] == false)
    }

    @Test func buildsParametersSkippingEmptyFields() throws {
        let fields = try demoFields()
        var values = BuildFormValues(fields: fields)
        values.text["testflight_groups"] = "Internal, Beta,"
        values.text["build_number"] = "42"
        values.flags["upload_testflight"] = true

        let parameters = try BuildForm.parameters(fields: fields, values: values)

        #expect(parameters == [
            "branch": .string("main"),
            "platform": .string("All platforms"),
            "configuration": .string("Release"),
            "xcode": .string("Latest release"),
            "testflight_groups": .array([.string("Internal"), .string("Beta")]),
            "build_number": .number(42),
            // run_tests vẫn là mặc định (bật) nên không gửi; chỉ gửi bật/tắt đã đổi so với mặc định
            "upload_testflight": .bool(true),
        ])
    }

    @Test func requiresMandatoryFields() throws {
        let fields = try demoFields()
        var values = BuildFormValues(fields: fields)
        values.text["branch"] = "   "
        #expect(throws: BuildFormError.required("branch")) {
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
        ("🧪 2 tests failed", "2 tests failed"),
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
        #expect(spokenIdentifier("sam.lee") == "sam lee")
        #expect(spokenIdentifier("xcode.build") == "xcode build")
        #expect(spokenIdentifier("runner-2") == "runner 2")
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
        let model = try await JobDetailViewModel(api: server, job: server.job(id: "j-demo-107"))

        await model.perform(.retry)

        let newJob = try #require(model.retriedJob)
        #expect(newJob.id != "j-demo-107")
        #expect(newJob.state == .queued)
        #expect(newJob.actionParams == model.job.actionParams)
    }

    @Test func swipeRetryAddsNewJobToList() async throws {
        let model = JobsViewModel(api: DemoCIServer())
        await model.load()
        let failed = try #require(model.jobs.first { JobDetailViewModel.canRetry($0) })
        let before = Set(model.jobs.map(\.id))

        await model.perform(.retry, on: failed)

        #expect(model.actionError == nil)
        #expect(model.actingJobID == nil)
        let newJob = try #require(model.jobs.first { !before.contains($0.id) })
        #expect(newJob.state == .queued)
    }

    @Test func swipeCancelUpdatesRowState() async throws {
        let model = JobsViewModel(api: DemoCIServer())
        await model.load()
        let running = try #require(model.jobs.first { JobDetailViewModel.canCancel($0) })

        await model.perform(.cancel, on: running)

        #expect(model.actionError == nil)
        #expect(model.jobs.first { $0.id == running.id }?.state == .cancelled)
    }

    @Test func swipeActionErrorDoesNotLookLikeLoadError() async throws {
        let server = DemoCIServer()
        let model = JobsViewModel(api: server)
        await model.load()
        let finished = try await server.job(id: "j-demo-106")   // đã xong: máy chủ từ chối huỷ

        await model.perform(.cancel, on: finished)

        #expect(model.actionError != nil)
        #expect(model.errorMessage == nil)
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
        #expect(model.requiredFields.map(\.id) == ["branch"])
        #expect(model.canSubmit)

        await model.submit()

        let job = try #require(model.createdJob)
        #expect(job.actionName == "xcode.build")
        #expect(job.actionParams?["branch"] == .string("main"))
    }

    @Test func resetIsOnlyNeededAfterEditing() async throws {
        let model = BuildViewModel(api: DemoCIServer())
        await model.loadForm()
        #expect(!model.hasChanges)

        let field = try #require(model.fields.first { $0.kind == .text })
        model.values.text[field.id] = "nhánh-khác"
        #expect(model.hasChanges)

        model.reset()
        #expect(!model.hasChanges)
    }

    @Test func cannotSubmitWithoutRequiredField() async {
        let model = BuildViewModel(api: DemoCIServer())
        await model.loadForm()
        model.values.text["branch"] = ""
        #expect(!model.canSubmit)
    }

    @Test func logFollowsUntilFinished() async {
        let model = LogViewModel(api: DemoCIServer(), jobID: "j-demo-106", isFinished: true)
        await model.follow()   // job đã xong: đọc một lần rồi dừng
        #expect(model.buffer.lines.last == "✅ Succeeded")
        // Dòng có mã màu ANSI đã được làm sạch
        #expect(model.buffer.lines.contains("✔ No issues found (84 files)"))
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
