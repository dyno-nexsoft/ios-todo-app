import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

// Tách khỏi LogView.swift (target app) để không phụ thuộc SwiftUI: nằm trong module CIFeatures,
// unit test chạy được trên Windows/Linux (xem docs/test-tren-windows.md).

/// ViewModel của log: đọc log theo từng đoạn byte, đọc tiếp khi job còn chạy.
///
/// Có bộ nhớ offline (Bài 15) thì hiện ngay log đã lưu của lần xem trước, rồi đọc lại từ máy chủ.
/// Rời màn hình (hoặc job xong) thì lưu phần cuối của log để lần sau xem được khi mất mạng.
@MainActor
@Observable
public final class LogViewModel {
    public private(set) var buffer = LogBuffer()
    public private(set) var errorMessage: String?
    public private(set) var isFinished: Bool
    public private(set) var hasLoaded = false
    /// Khác `nil`: đang hiện log đã lưu lúc này, chưa đọc được bản mới từ máy chủ.
    public private(set) var cachedAt: Date?

    private let api: any CIAPI
    private let jobID: String
    private var offset = 0
    /// Bộ nhớ offline của máy chủ đang kết nối. `nil` = không lưu (unit test cũ, Preview).
    private let cache: OfflineCache?
    /// Đã đọc được log từ máy chủ ít nhất một lần: chỉ khi đó mới có log mới để lưu.
    private var hasFetched = false

    public init(api: any CIAPI, jobID: String, isFinished: Bool, cache: OfflineCache? = nil) {
        self.api = api
        self.jobID = jobID
        self.isFinished = isFinished
        self.cache = cache
    }

    /// Đọc phần log mới (từ `offset`), lặp lại định kỳ (`AppConfig.Refresh.log`) cho tới khi job xong.
    ///
    /// Đây là kiểu "polling": hỏi máy chủ định kỳ. API này không có WebSocket/streaming,
    /// nên polling là cách đơn giản và đủ dùng.
    public func follow() async {
        showCachedLog()
        while !Task.isCancelled {
            await fetchNewPart()
            if isFinished { break }
            try? await Task.sleep(for: AppConfig.Refresh.log)
        }
        // Job xong, hoặc rời màn hình (`.task` huỷ vòng lặp): lưu lại log vừa xem
        saveToCache()
    }

    private func fetchNewPart() async {
        do {
            let chunk = try await api.log(id: jobID, offset: offset)
            if cachedAt != nil {
                // Đang hiện log đã lưu: máy chủ trả log từ đầu (offset 0), thay hẳn bản đã lưu.
                buffer = LogBuffer()
                cachedAt = nil
            }
            buffer.append(chunk.data)
            offset = chunk.nextOffset
            hasLoaded = true
            hasFetched = true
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

// MARK: - Bộ nhớ offline

extension LogViewModel {
    /// Hiện ngay log đã lưu trong lúc chờ máy chủ.
    private func showCachedLog() {
        guard !hasFetched, let cached = cache?.log(jobID: jobID) else { return }
        var restored = LogBuffer()
        restored.append(Data(cached.text.utf8))
        buffer = restored
        cachedAt = cached.savedAt
        hasLoaded = true
    }

    /// Lưu phần cuối của log (xem `OfflineCachePolicy.logTail`). Log trống thì không lưu.
    private func saveToCache() {
        guard hasFetched, let cache, !buffer.displayLines.isEmpty else { return }
        cache.saveLog(buffer.text, jobID: jobID)
    }
}
