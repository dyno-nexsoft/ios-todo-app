import CIModels
import CINetworking
import SwiftUI

/// Mở chi tiết job khi mới chỉ có id (từ deep link hoặc thông báo): tải job rồi hiện `JobDetailView`.
///
/// Chạm vào dòng trong danh sách thì đã có sẵn dữ liệu job nên đi thẳng vào JobDetailView.
struct JobLoaderView: View {
    let api: any CIAPI
    let jobID: String

    @State private var job: Job?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let job {
                JobDetailView(api: api, job: job)
            } else if let errorMessage {
                // Link tới job không còn trên máy chủ, hoặc mất mạng
                List {
                    ErrorRow(message: errorMessage) {
                        Task { await load() }
                    }
                }
                .navigationTitle("Không mở được job")
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ProgressView("Đang tải…")
            }
        }
        .hidesTabBarDuringAudit()
        .task {
            if job == nil { await load() }
        }
    }

    private func load() async {
        errorMessage = nil
        do {
            job = try await api.job(id: jobID)
        } catch {
            errorMessage = describe(error)
        }
    }
}

#Preview {
    NavigationStack {
        JobLoaderView(api: DemoCIServer.shared, jobID: "j-demo-107")
    }
}
