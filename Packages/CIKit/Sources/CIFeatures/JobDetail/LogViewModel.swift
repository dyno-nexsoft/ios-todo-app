import CIModels
import CINetworking
import CIShared
import Foundation
import Observation

// Tách khỏi LogView.swift (target app) để không phụ thuộc SwiftUI: nằm trong module CIFeatures,
// unit test chạy được trên Windows/Linux (xem docs/test-tren-windows.md).

/// ViewModel của log: hiện log của job, cập nhật trực tiếp khi job còn chạy, tìm chữ trong log.
///
/// Log mới đến qua `LiveLogHub` dưới dạng `AsyncStream` (Bài 26): màn Log và mục "Log trực tiếp"
/// của màn chi tiết job dùng chung một hub, nên cùng xem một job thì chỉ có một vòng hỏi máy chủ.
///
/// Có bộ nhớ offline (Bài 15) thì hiện ngay log đã lưu của lần xem trước, rồi đọc lại từ máy chủ.
/// Rời màn hình (hoặc job xong) thì lưu phần cuối của log để lần sau xem được khi mất mạng.
@MainActor
@Observable
public final class LogViewModel {
    public private(set) var buffer: LogBuffer
    public private(set) var errorMessage: String?
    public private(set) var isFinished: Bool
    public private(set) var hasLoaded = false
    /// Khác `nil`: đang hiện log đã lưu lúc này, chưa đọc được bản mới từ máy chủ.
    public private(set) var cachedAt: Date?
    /// Tăng mỗi lần log có thêm chữ. View dựa vào số này để tự cuộn xuống cuối: số dòng không dùng
    /// được, vì khi chạm giới hạn `LogBuffer.maxLines` số dòng đứng yên dù vẫn có dòng mới.
    public private(set) var updateCount = 0

    /// Chữ trong ô tìm kiếm. Đổi thì tìm lại sau `searchDebounce` (gõ tiếp thì huỷ lần tìm cũ).
    public var searchText = "" {
        didSet {
            guard searchText != oldValue else { return }
            scheduleSearch(debounce: true)
        }
    }

    /// Số thứ tự (trong `buffer.displayLines`) của các dòng khớp ô tìm kiếm.
    /// `nil` = không tìm (hiện mọi dòng), hoặc đang chờ lần tìm đầu tiên xong.
    public private(set) var matchingLines: [Int]?

    /// Chờ người dùng ngừng gõ chừng này rồi mới tìm (debounce).
    public static let searchDebounce: Duration = .milliseconds(300)

    private let liveLogs: LiveLogHub
    private let jobID: String
    private let maxLines: Int
    /// Đồng hồ để chờ debounce. App dùng `ContinuousClock`, test dùng đồng hồ giả.
    private let clock: any Clock<Duration>
    /// Lần tìm đang chờ hoặc đang chạy. Gõ tiếp thì huỷ nó trước khi tạo lần mới.
    @ObservationIgnored private(set) var searchTask: Task<Void, Never>?
    /// Bộ nhớ offline của máy chủ đang kết nối. `nil` = không lưu (unit test cũ, Preview).
    private let cache: OfflineCache?
    /// Đã đọc được log từ máy chủ ít nhất một lần: chỉ khi đó mới có log mới để lưu.
    private var hasFetched = false

    /// - Parameters:
    ///   - liveLogs: hub log trực tiếp dùng chung của máy chủ đang kết nối. `nil` = tạo hub riêng
    ///     (unit test, Preview).
    ///   - maxLines: giữ tối đa chừng này dòng cuối (mục "Log trực tiếp" chỉ cần vài trăm dòng).
    ///   - clock: đồng hồ để chờ debounce khi tìm kiếm.
    public init(
        api: any CIAPI,
        jobID: String,
        isFinished: Bool,
        cache: OfflineCache? = nil,
        liveLogs: LiveLogHub? = nil,
        maxLines: Int = LogBuffer.defaultMaxLines,
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.jobID = jobID
        self.isFinished = isFinished
        self.cache = cache
        self.liveLogs = liveLogs ?? LiveLogHub(api: api)
        self.maxLines = maxLines
        self.clock = clock
        buffer = LogBuffer(maxLines: maxLines)
    }

    /// Nghe log trực tiếp cho tới khi job xong, hoặc tới khi Task bị huỷ.
    ///
    /// Gọi trong `.task` của View: rời màn hình thì SwiftUI huỷ Task, `for await` dừng lại, stream
    /// kết thúc và hub biết bớt một người nghe. Không cần tự dừng gì cả.
    public func follow() async {
        showCachedLog()
        let events = await liveLogs.events(jobID: jobID, alreadyFinished: isFinished)
        var isFirstChunk = true
        for await event in events {
            apply(event, replacesLog: isFirstChunk)
            if case .received = event { isFirstChunk = false }
        }
        // Job xong, hoặc rời màn hình: lưu lại log vừa xem
        saveToCache()
    }

    /// - Parameter replacesLog: sự kiện `.received` đầu tiên của lần nghe này. Hub luôn gửi trước tiên log
    ///   TỪ ĐẦU (phát lại phần đã đọc), nên nó thay hẳn những gì đang hiện: log đã lưu offline, hoặc log
    ///   của lần nghe trước. `.task` chạy lại `follow()` mỗi lần View hiện lại (chuyển tab rồi quay về),
    ///   nối thêm thay vì thay thì log bị lặp.
    private func apply(_ event: LiveLogEvent, replacesLog: Bool) {
        switch event {
        case .received(let data):
            if replacesLog {
                buffer = LogBuffer(maxLines: maxLines)
                cachedAt = nil
            }
            buffer.append(data)
            let changed = replacesLog || !data.isEmpty
            if changed { updateCount += 1 }
            hasLoaded = true
            hasFetched = true
            errorMessage = nil
            // Đang tìm: tìm lại ngay trên log mới (không chờ, người dùng không gõ gì)
            if changed, LogSearch.isActive(searchText) {
                scheduleSearch(debounce: false)
            }
        case .failed(let message):
            errorMessage = message
        case .finished:
            isFinished = true
        }
    }
}

// MARK: - Tìm trong log

extension LogViewModel {
    /// Huỷ lần tìm cũ, rồi tạo lần tìm mới (chờ `searchDebounce` trước nếu `debounce`).
    ///
    /// Đây là cách "debounce" thủ công: mỗi phím gõ tạo một Task chờ 300 ms. Gõ phím kế tiếp trước khi
    /// hết giờ thì Task cũ bị huỷ, lệnh chờ của nó ném `CancellationError`, nên nó không bao giờ tìm.
    /// Chỉ Task của phím cuối cùng chờ đủ giờ và tìm thật.
    private func scheduleSearch(debounce: Bool) {
        searchTask?.cancel()
        searchTask = nil
        let query = searchText
        guard LogSearch.isActive(query) else {
            matchingLines = nil
            return
        }
        let clock = clock
        // Task tạo trong code `@MainActor` cũng chạy trên main actor; chỗ `await` thì nhường main thread.
        searchTask = Task { [weak self] in
            do {
                if debounce {
                    try await clock.sleep(for: Self.searchDebounce)
                }
                guard let lines = self?.buffer.displayLines else { return }
                let found = try await LogSearch.matchingLines(in: lines, query: query)
                // Tìm xong mà Task đã bị huỷ (người dùng vừa gõ chữ khác): kết quả đã cũ, bỏ đi
                try Task.checkCancellation()
                self?.matchingLines = found
            } catch {
                // Chỉ có thể là CancellationError: đã có lần tìm mới hơn, không làm gì.
            }
        }
    }
}

// MARK: - Bộ nhớ offline

extension LogViewModel {
    /// Hiện ngay log đã lưu trong lúc chờ máy chủ.
    private func showCachedLog() {
        guard !hasFetched, let cached = cache?.log(jobID: jobID) else { return }
        var restored = LogBuffer(maxLines: maxLines)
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
