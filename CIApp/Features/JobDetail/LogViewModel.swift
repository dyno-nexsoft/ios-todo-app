import Foundation
import Observation

// Tách khỏi LogView.swift để không phụ thuộc SwiftUI: Package.swift biên dịch file này
// và chạy unit test trên Windows/Linux (xem docs/test-tren-windows.md).

/// ViewModel của log: đọc log theo từng đoạn byte, đọc tiếp khi job còn chạy.
@MainActor
@Observable
final class LogViewModel {
    private(set) var buffer = LogBuffer()
    private(set) var errorMessage: String?
    private(set) var isFinished: Bool
    private(set) var hasLoaded = false

    private let api: any CIAPI
    private let jobID: String
    private var offset = 0

    init(api: any CIAPI, jobID: String, isFinished: Bool) {
        self.api = api
        self.jobID = jobID
        self.isFinished = isFinished
    }

    /// Đọc phần log mới (từ `offset`), lặp lại định kỳ (`AppConfig.Refresh.log`) cho tới khi job xong.
    ///
    /// Đây là kiểu "polling": hỏi máy chủ định kỳ. API này không có WebSocket/streaming,
    /// nên polling là cách đơn giản và đủ dùng.
    func follow() async {
        while !Task.isCancelled {
            await fetchNewPart()
            if isFinished { return }
            try? await Task.sleep(for: AppConfig.Refresh.log)
        }
    }

    private func fetchNewPart() async {
        do {
            let chunk = try await api.log(id: jobID, offset: offset)
            buffer.append(chunk.data)
            offset = chunk.nextOffset
            hasLoaded = true
            errorMessage = nil

            // Không có gì mới: hỏi xem job đã xong chưa. Xong rồi thì đọc lần cuối rồi dừng.
            if chunk.data.isEmpty, !isFinished {
                let job = try await api.job(id: jobID)
                if job.state.isFinished {
                    let last = try await api.log(id: jobID, offset: offset)
                    buffer.append(last.data)
                    offset = last.nextOffset
                    isFinished = true
                }
            }
        } catch {
            errorMessage = describe(error)
        }
    }
}
