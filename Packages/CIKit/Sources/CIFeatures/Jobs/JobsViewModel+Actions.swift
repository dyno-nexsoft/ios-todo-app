import CIModels
import CINetworking

// Thao tác nhanh ngay trên danh sách job (Bài 33), tách khỏi JobsViewModel.swift cho file không quá 400 dòng.
public extension JobsViewModel {
    /// Vuốt một dòng (Bài 33): huỷ, chạy lại hoặc ưu tiên job không cần mở màn chi tiết, xong thì tải lại
    /// trang đầu. Thao tác nào hợp lệ do `JobDetailViewModel.canCancel(_:)`… quyết định, chung với menu "…".
    func perform(_ action: JobDetailViewModel.Action, on job: Job) async {
        guard actingJobID == nil else { return }
        actingJobID = job.id
        defer { actingJobID = nil }
        do {
            switch action {
            case .cancel: _ = try await api.cancel(id: job.id)
            case .retry: _ = try await api.retry(id: job.id)
            case .promote: _ = try await api.promote(id: job.id)
            }
            actionError = nil
        } catch {
            actionError = describe(error)
            return
        }
        await refreshHead()
    }
}
