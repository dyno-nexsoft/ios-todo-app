import CIModels
import CINetworking
import CIShared
import Foundation

// Bài 26: log trực tiếp bằng AsyncStream, dùng chung giữa các màn hình nhờ một `actor`.
// Xem docs/bai-26-swift-concurrency.md.
// Bài 32: log đến qua luồng Server-Sent Events khi máy chủ có, hỏi định kỳ chỉ còn là dự phòng.
// Xem docs/bai-32-server-sent-events.md.

/// Một sự kiện của log trực tiếp (xem `LiveLogHub`).
public enum LiveLogEvent: Sendable, Equatable {
    /// Đọc được log: phần mới. Người nghe đến sau nhận trước tiên MỘT sự kiện chứa mọi byte đã đọc
    /// từ đầu log. Rỗng khi chỉ để báo "đã đọc được" (lần đọc đầu, hoặc đọc lại được sau lỗi).
    case received(Data)
    /// Lần đọc này lỗi (mất mạng…). Log trực tiếp vẫn chạy và thử lại sau một chu kỳ.
    case failed(String)
    /// Job đã xong và đã đọc phần cuối của log: sau sự kiện này stream kết thúc.
    case finished
}

/// Đọc log của các job đang chạy và phát cho mọi màn hình đang xem, MỖI JOB MỘT VÒNG ĐỌC.
///
/// Cách đọc (Bài 32): job đang chạy thì mở luồng SSE (`CIAPI.jobEvents`), máy chủ tự đẩy log về ngay khi
/// có. Rớt mạng thì nối lại với `Last-Event-ID` (giãn dần 1, 2, 4… giây). Luồng không dùng được (máy chủ
/// cũ trả 404, nền tảng không hỗ trợ, nối hỏng nhiều lần liền) thì quay về cách của Bài 26: hỏi
/// `api.log` mỗi 2 giây. Màn hình không cần biết đang dùng cách nào: sự kiện phát ra y hệt nhau.
///
/// Màn chi tiết job (mục "Log trực tiếp") và màn Log có thể cùng xem một job. Không có hub, mỗi màn
/// tự hỏi máy chủ mỗi 2 giây: gấp đôi số yêu cầu, và hai màn thấy log lệch nhau. Hub giữ một "feed"
/// cho mỗi job: một vòng đọc, một bộ đệm byte đã đọc, và danh sách người nghe (`AsyncStream`).
/// Người nghe đầu tiên khởi động vòng đọc, người nghe cuối cùng rời đi thì vòng đọc bị huỷ.
///
/// Vì sao là `actor` chứ không phải `@MainActor`?
/// - Trạng thái của hub (feed, bộ đệm, người nghe) bị đọc ghi từ nhiều nơi cùng lúc: vòng đọc chạy
///   nền, các màn hình đăng ký và huỷ đăng ký, `onTermination` của stream gọi từ luồng bất kỳ. Actor
///   bảo đảm mỗi lúc chỉ một đoạn code chạm vào trạng thái đó (không data race), Swift 6 kiểm tra lúc
///   biên dịch.
/// - Nhưng hub không vẽ gì cả. Đặt nó trên main actor thì việc nối byte, cắt bộ đệm 2 MB, phát sự
///   kiện đều chiếm main thread, nơi đang lo cuộn và vẽ log. Actor riêng chạy trên luồng nền; chỉ
///   ViewModel (`LogViewModel`, `@MainActor`) nhận sự kiện trên main thread để cập nhật giao diện.
///
/// Reentrancy (tái nhập): actor chỉ "khoá" giữa hai lần `await`. Trong lúc vòng đọc chờ máy chủ trả
/// lời (`await api.log`), actor rảnh và nhận việc khác: người nghe cuối rời đi (feed bị xoá), rồi một
/// người nghe mới đến (feed MỚI cho cùng job). Nên sau mỗi `await`, vòng đọc kiểm tra lại feed của nó
/// còn không (`isCurrent`, so `generation`), không dùng lại giá trị đã đọc trước `await`.
public actor LiveLogHub {
    /// Mặc định giữ tối đa chừng này byte log mỗi job để phát lại cho người nghe đến sau. Log build có
    /// thể dài hàng chục MB; màn hình cũng chỉ giữ 20.000 dòng cuối (`LogBuffer`).
    public static let defaultMaxBufferedBytes = 2_000_000

    /// Một job đang được đọc.
    private struct Feed {
        /// Số thứ tự của feed. Feed bị xoá rồi tạo lại cho cùng job thì có số mới.
        let generation: Int
        /// `false`: job đã xong khi mở, chỉ đọc một lần. Người nghe muốn theo dõi đến thì đổi thành `true`.
        var followsUntilFinished: Bool
        var subscribers: [Int: AsyncStream<LiveLogEvent>.Continuation] = [:]
        /// Phần log đã đọc (để phát lại), có thể đã bỏ bớt phần đầu khi quá dài.
        var data = Data()
        /// Đọc tiếp từ byte này (vị trí trong log trên máy chủ).
        var offset = 0
        var hasFetched = false
        /// Lỗi của lần đọc gần nhất. Có lỗi thì lần đọc được kế tiếp phải báo, dù không có chữ mới.
        var lastError: String?
        var task: Task<Void, Never>?
    }

    private let api: any CIAPI
    private let interval: Duration
    /// Đồng hồ để chờ giữa hai lần đọc. App dùng `ContinuousClock`, test dùng đồng hồ giả để không
    /// phải chờ 2 giây thật (docs/bai-26-swift-concurrency.md, mục "Test không phụ thuộc thời gian thật: đồng hồ giả").
    private let clock: any Clock<Duration>
    private let maxBufferedBytes: Int
    /// Chờ bao lâu trước khi nối lại luồng SSE vừa rớt (Bài 32).
    private let retryBackoff: RetryBackoff
    private var feeds: [String: Feed] = [:]
    /// Số tăng dần, dùng làm mã người nghe và `generation` của feed.
    private var counter = 0

    /// - Parameters:
    ///   - interval: bao lâu đọc lại một lần (API của máy chủ chỉ có "đọc log từ byte thứ n", không
    ///     stream được, nên hỏi lại theo chu kỳ).
    ///   - clock: đồng hồ để chờ giữa hai lần đọc.
    ///   - maxBufferedBytes: giữ tối đa chừng này byte mỗi job để phát lại cho người nghe đến sau.
    ///   - retryBackoff: thời gian chờ trước khi nối lại luồng SSE (đo bằng `clock`).
    public init(
        api: any CIAPI,
        interval: Duration = AppConfig.Refresh.log,
        clock: any Clock<Duration> = ContinuousClock(),
        maxBufferedBytes: Int = LiveLogHub.defaultMaxBufferedBytes,
        retryBackoff: RetryBackoff = RetryBackoff()
    ) {
        self.api = api
        self.interval = interval
        self.clock = clock
        self.maxBufferedBytes = maxBufferedBytes
        self.retryBackoff = retryBackoff
    }

    /// Nghe log của một job.
    ///
    /// Stream kết thúc khi job xong (sau `.finished`), hoặc khi người nghe ngừng nghe: Task đang lặp
    /// `for await` bị huỷ (rời màn hình, `.task` của SwiftUI tự huỷ), hay stream bị bỏ đi. Khi đó
    /// `onTermination` báo cho hub; hết người nghe thì vòng đọc của job dừng.
    ///
    /// - Parameter alreadyFinished: job đã xong lúc mở màn hình: chỉ đọc một lần rồi kết thúc stream.
    public func events(jobID: String, alreadyFinished: Bool = false) -> AsyncStream<LiveLogEvent> {
        // `makeStream`: tạo stream và "đầu phát" (continuation) cùng lúc, ngay trong actor. Đăng ký
        // xong trước khi trả stream ra, nên không có khoảng hở để sự kiện bị lỡ.
        let (stream, continuation) = AsyncStream.makeStream(of: LiveLogEvent.self)
        counter += 1
        let subscriberID = counter

        if feeds[jobID] == nil {
            startFeed(jobID: jobID, followsUntilFinished: !alreadyFinished)
        } else if !alreadyFinished {
            feeds[jobID]?.followsUntilFinished = true
        }
        if let feed = feeds[jobID] {
            // Người nghe đến sau: phát lại phần đã đọc, như thể đã nghe từ đầu
            if feed.hasFetched { continuation.yield(.received(feed.data)) }
            if let error = feed.lastError { continuation.yield(.failed(error)) }
        }
        feeds[jobID]?.subscribers[subscriberID] = continuation

        // Gọi khi stream kết thúc vì bất kỳ lý do gì. Closure này không chạy trong actor (có thể ở
        // luồng bất kỳ), nên không sửa thẳng `feeds` được: nhờ actor làm bằng một Task.
        // `weak`: hub giữ continuation, continuation giữ closure này; giữ mạnh thì thành vòng tham chiếu.
        continuation.onTermination = { [weak self] _ in
            guard let self else { return }
            Task { await self.unsubscribe(subscriberID, from: jobID) }
        }
        return stream
    }

    // MARK: - Feed

    private func startFeed(jobID: String, followsUntilFinished: Bool) {
        counter += 1
        let generation = counter
        feeds[jobID] = Feed(generation: generation, followsUntilFinished: followsUntilFinished)
        // Task không cấu trúc (unstructured): sống lâu hơn lời gọi `events`, dừng khi bị huỷ
        // (hết người nghe) hoặc job xong. Task tạo trong actor chạy trên chính actor này.
        feeds[jobID]?.task = Task { await self.run(jobID: jobID, generation: generation) }
    }

    private func unsubscribe(_ subscriberID: Int, from jobID: String) {
        guard feeds[jobID]?.subscribers.removeValue(forKey: subscriberID) != nil else { return }
        if feeds[jobID]?.subscribers.isEmpty == true {
            // Hết người nghe: huỷ vòng đọc (lời gọi máy chủ đang chờ, hoặc lần chờ đồng hồ, ném
            // CancellationError) và quên feed. Lần mở sau đọc lại từ đầu.
            feeds.removeValue(forKey: jobID)?.task?.cancel()
        }
    }

    /// Feed đang chạy cho `jobID` vẫn là feed `generation` (chưa bị xoá, chưa bị thay bằng feed mới).
    private func isCurrent(_ jobID: String, _ generation: Int) -> Bool {
        feeds[jobID]?.generation == generation
    }

    /// Job đang chạy: nghe luồng SSE trước. Luồng không dùng được thì hỏi định kỳ (từ byte đã đọc tới).
    /// Job đã xong khi mở: chỉ cần đọc một lần, hỏi thẳng `api.log` cho nhẹ.
    private func run(jobID: String, generation: Int) async {
        if feeds[jobID]?.followsUntilFinished == true,
           await stream(jobID: jobID, generation: generation) == .ended {
            return
        }
        await poll(jobID: jobID, generation: generation)
    }

    /// Vòng đọc của một feed: đọc phần mới, phát cho người nghe, chờ một chu kỳ, lặp lại.
    private func poll(jobID: String, generation: Int) async {
        while isCurrent(jobID, generation), let offset = feeds[jobID]?.offset {
            do {
                let chunk = try await api.log(id: jobID, offset: offset)
                // ⚠️ Sau `await`: feed có thể đã bị xoá hoặc thay mới trong lúc chờ (reentrancy).
                guard isCurrent(jobID, generation) else { return }
                deliver(chunk, jobID: jobID)

                guard feeds[jobID]?.followsUntilFinished == true else {
                    close(jobID, finished: false)   // job đã xong từ trước: chỉ cần đọc một lần
                    return
                }
                // Không có gì mới: hỏi xem job đã xong chưa. Xong thì đọc lần cuối rồi dừng.
                if chunk.data.isEmpty, try await api.job(id: jobID).state.isFinished {
                    guard isCurrent(jobID, generation), let offset = feeds[jobID]?.offset else { return }
                    let last = try await api.log(id: jobID, offset: offset)
                    guard isCurrent(jobID, generation) else { return }
                    deliver(last, jobID: jobID)
                    close(jobID, finished: true)
                    return
                }
            } catch {
                // Bị huỷ (hết người nghe) không phải lỗi mạng: dừng im lặng
                guard !Task.isCancelled, isCurrent(jobID, generation) else { return }
                fail(describe(error), jobID: jobID)
                if feeds[jobID]?.followsUntilFinished != true {
                    close(jobID, finished: false)
                    return
                }
            }
            do {
                try await clock.sleep(for: interval)
            } catch {
                return   // bị huỷ trong lúc chờ
            }
        }
    }

    // MARK: - Luồng SSE (Bài 32)

    private enum StreamOutcome {
        /// Xong việc: job đã xong, hết người nghe, hoặc feed đã bị thay.
        case ended
        /// Luồng không dùng được: chuyển sang hỏi định kỳ.
        case unavailable
    }

    /// Nghe luồng sự kiện của job, tự nối lại khi rớt, cho tới khi job xong.
    ///
    /// Nối lại gửi `lastEventID` (id của sự kiện cuối đã nhận, dạng `<seq>/<offset>`): máy chủ phát tiếp
    /// đúng chỗ đó. Nếu máy chủ vẫn gửi thừa (id cũ), `deliverStreamed` bỏ phần log đã có theo vị trí byte.
    private func stream(jobID: String, generation: Int) async -> StreamOutcome {
        var backoff = retryBackoff
        var failures = 0
        var lastEventID: String?
        while isCurrent(jobID, generation) {
            var received = false
            do {
                for try await event in api.jobEvents(id: jobID, lastEventID: lastEventID) {
                    // ⚠️ Sau mỗi `await` (chờ sự kiện): feed có thể đã bị xoá hoặc thay (reentrancy)
                    guard isCurrent(jobID, generation) else { return .ended }
                    if !received {
                        received = true
                        failures = 0
                        backoff.reset()
                    }
                    if let id = event.id { lastEventID = id }
                    if try await handle(event, jobID: jobID, generation: generation) { return .ended }
                }
                // Luồng đóng mà chưa có `finished` (máy chủ khởi động lại, proxy cắt): nối lại bên dưới
            } catch {
                if let outcome = streamFailed(error, jobID: jobID, generation: generation) { return outcome }
            }
            guard !Task.isCancelled, isCurrent(jobID, generation) else { return .ended }
            if !received {
                failures += 1
                // Nối mãi không được (proxy chặn kết nối dài…): hỏi định kỳ chắc ăn hơn
                if failures >= AppConfig.Streaming.maxFailedAttempts { return .unavailable }
            }
            do {
                try await clock.sleep(for: backoff.nextDelay())
            } catch {
                return .ended   // bị huỷ trong lúc chờ
            }
        }
        return .ended
    }

    /// Luồng ném lỗi. Trả về cách kết thúc nếu không nên nối lại; `nil` = lỗi mạng, đã báo, nối lại sau.
    private func streamFailed(_ error: any Error, jobID: String, generation: Int) -> StreamOutcome? {
        // Bị huỷ (hết người nghe) không phải lỗi mạng: dừng im lặng
        guard !Task.isCancelled, isCurrent(jobID, generation) else { return .ended }
        if let ciError = error as? CIError, ciError.meansStreamUnavailable { return .unavailable }
        fail(describe(error), jobID: jobID)
        return nil
    }

    /// Xử lý một sự kiện của luồng. Trả `true` khi feed đã đóng (job xong).
    private func handle(_ event: JobStreamEvent, jobID: String, generation: Int) async throws -> Bool {
        switch event.kind {
        case .log(let chunk):
            try await deliverStreamed(Data(chunk.utf8), endOffset: event.logOffset, jobID: jobID, generation: generation)
        case .finished:
            markReachable(jobID)
            close(jobID, finished: true)
            return true
        case .error:
            // Trục trặc của JOB (không phải của kết nối), job có thể vẫn chạy và dòng lỗi thật đã nằm trong
            // log. Không hiện như lỗi mạng. Nguồn của luồng hỏng thì máy chủ đóng luồng: nối lại ở trên.
            markReachable(jobID)
        case .queued, .started, .promoted, .status, .unknown:
            markReachable(jobID)
        }
        return false
    }

    /// Một đoạn log từ luồng, kết thúc ở byte `endOffset` (bắt đầu ở `endOffset - data.count`). So với
    /// byte đã có (`offset` của feed):
    /// - đã có hết (nối lại, máy chủ gửi thừa): bỏ, không hiện log hai lần;
    /// - có một phần: chỉ lấy phần mới;
    /// - hở một khúc (lỡ log): đọc bù bằng `api.log` từ byte đã có. Các đoạn sau trùng phần đọc bù thì bị bỏ.
    private func deliverStreamed(_ data: Data, endOffset: Int?, jobID: String, generation: Int) async throws {
        guard let offset = feeds[jobID]?.offset else { return }
        guard let end = endOffset else {
            // Máy chủ không nói vị trí: chỉ còn cách tin là nối tiếp
            deliver(LogChunk(data: data, nextOffset: offset + data.count), jobID: jobID)
            return
        }
        if end - data.count > offset {
            let caughtUp = try await api.log(id: jobID, offset: offset)
            guard isCurrent(jobID, generation) else { return }
            deliver(caughtUp, jobID: jobID)
        } else if end > offset {
            deliver(LogChunk(data: Data(data.suffix(end - offset)), nextOffset: end), jobID: jobID)
        } else {
            markReachable(jobID)
        }
    }

    /// Kết nối tốt nhưng không có chữ mới: báo cho người nghe nếu họ đang chờ tin "đọc được" (lần đầu,
    /// hoặc sau một lỗi). Không thì không phát gì.
    private func markReachable(_ jobID: String) {
        guard let offset = feeds[jobID]?.offset else { return }
        deliver(LogChunk(data: Data(), nextOffset: offset), jobID: jobID)
    }

    // MARK: - Phát sự kiện

    private func deliver(_ chunk: LogChunk, jobID: String) {
        // Chỉ đọc vài giá trị nhỏ, không giữ bản sao cả `Feed`: bản sao còn sống thì lệnh `append`
        // bên dưới phải chép lại toàn bộ bộ đệm (copy-on-write của Data).
        guard let hasFetched = feeds[jobID]?.hasFetched, let subscribers = feeds[jobID]?.subscribers else { return }
        // Chữ trống chỉ cần báo khi người nghe đang chờ tin "đọc được": lần đầu, hoặc sau một lỗi
        let announce = !chunk.data.isEmpty || !hasFetched || feeds[jobID]?.lastError != nil
        feeds[jobID]?.data.append(chunk.data)   // sửa thẳng trong dictionary
        feeds[jobID]?.offset = chunk.nextOffset
        feeds[jobID]?.hasFetched = true
        feeds[jobID]?.lastError = nil
        trimBuffer(jobID: jobID)
        guard announce else { return }
        for subscriber in subscribers.values {
            subscriber.yield(.received(chunk.data))
        }
    }

    private func fail(_ message: String, jobID: String) {
        guard let subscribers = feeds[jobID]?.subscribers else { return }
        feeds[jobID]?.lastError = message
        for subscriber in subscribers.values {
            subscriber.yield(.failed(message))
        }
    }

    /// Kết thúc feed: báo người nghe (nếu job đã xong), đóng mọi stream, quên feed.
    private func close(_ jobID: String, finished: Bool) {
        guard let feed = feeds.removeValue(forKey: jobID) else { return }
        for subscriber in feed.subscribers.values {
            if finished { subscriber.yield(.finished) }
            subscriber.finish()
        }
    }

    /// Bộ đệm quá `maxBufferedBytes`: bỏ phần đầu, cắt ở đầu một dòng để không cắt đôi ký tự UTF-8.
    private func trimBuffer(jobID: String) {
        guard let data = feeds[jobID]?.data, data.count > maxBufferedBytes else { return }
        let cut = data.index(data.endIndex, offsetBy: -maxBufferedBytes)
        let start = data[cut...].firstIndex(of: UInt8(ascii: "\n")).map { data.index(after: $0) } ?? cut
        feeds[jobID]?.data = Data(data[start...])
    }
}

// MARK: - Cho unit test

extension LiveLogHub {
    /// Số job đang có vòng đọc.
    var activeFeedCount: Int { feeds.count }

    /// Số byte đang giữ để phát lại của một job. `nil` = job không có feed.
    func bufferedByteCount(jobID: String) -> Int? {
        feeds[jobID]?.data.count
    }
}
