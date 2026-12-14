import Foundation
import Observation

/// ViewModel form build: tải mô tả form từ `openapi.json`, kiểm tra dữ liệu nhập, gửi yêu cầu build.
@MainActor
@Observable
final class BuildViewModel {
    private(set) var fields: [FormField] = []
    var values = BuildFormValues()
    private(set) var isLoadingForm = false
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?
    /// Job vừa tạo: màn hình chuyển sang chi tiết job này.
    var createdJob: Job?

    private let api: any CIAPI
    /// Analytics (Bài 20): đếm số lần bắt đầu build. Mặc định không gửi gì (unit test cũ, Preview).
    private let telemetry: Telemetry

    init(api: any CIAPI, telemetry: Telemetry = .disabled) {
        self.api = api
        self.telemetry = telemetry
    }

    var requiredFields: [FormField] { fields.filter(\.isRequired) }
    var optionalFields: [FormField] { fields.filter { !$0.isRequired } }

    /// Đủ ô bắt buộc thì mới bật nút "Bắt đầu build".
    var canSubmit: Bool {
        !fields.isEmpty && !isSubmitting && requiredFields.allSatisfy {
            !values.text[$0.id, default: ""].trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    func loadForm() async {
        guard fields.isEmpty else { return }
        isLoadingForm = true
        defer { isLoadingForm = false }
        do {
            let spec = try await api.openAPISpec()
            fields = try BuildForm.fields(fromOpenAPI: spec)
            values = BuildFormValues(fields: fields)
            errorMessage = nil
        } catch {
            errorMessage = describe(error)
        }
    }

    func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let parameters = try BuildForm.parameters(fields: fields, values: values)
            createdJob = try await api.startBuild(parameters)
            errorMessage = nil
            // Chỉ báo "đã bắt đầu build", không kèm tham số build hay tên nhánh
            telemetry.track(.buildStarted)
        } catch {
            errorMessage = describe(error)
        }
    }

    /// Về giá trị ban đầu (sau khi build xong, muốn build tiếp).
    func reset() {
        values = BuildFormValues(fields: fields)
    }
}
