import CIModels
import CIShared
import Foundation

/// Gọi máy chủ CI thật qua HTTP(S), dùng `URLSession` + `async/await`.
public final class HTTPCIClient: CIAPI {
    /// Ví dụ `https://ci.local/api/v1`. Mọi đường dẫn (`jobs`, `health`…) nối vào sau.
    public let baseURL: URL
    private let apiKey: String?
    private let trustDelegate: TrustDelegate
    private let session: URLSession

    /// - Parameter configuration: mặc định `.ephemeral` (không lưu cache, cookie ra đĩa).
    ///   Unit test truyền vào cấu hình có `protocolClasses` giả để không cần mạng thật.
    public init(
        baseURL: URL,
        apiKey: String?,
        pinnedFingerprint: String?,
        configuration: URLSessionConfiguration = .ephemeral
    ) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        trustDelegate = TrustDelegate(pinnedFingerprint: pinnedFingerprint)
        configuration.timeoutIntervalForRequest = AppConfig.requestTimeout
        session = URLSession(configuration: configuration, delegate: trustDelegate, delegateQueue: nil)
    }

    deinit {
        // URLSession giữ delegate cho tới khi bị huỷ: không gọi thì rò rỉ bộ nhớ.
        session.finishTasksAndInvalidate()
    }

    // MARK: - Đọc (không cần API key)

    public func health() async throws -> ServerHealth {
        try await decode(ServerHealth.self, from: send(request("health")).data)
    }

    public func status() async throws -> ServerStatus {
        try await decode(ServerStatus.self, from: send(request("status")).data)
    }

    public func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage {
        var query = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "fields", value: "summary"),   // bỏ các trường nặng không cần cho danh sách
        ]
        if let state { query.append(URLQueryItem(name: "state", value: state.rawValue)) }
        if let cursor { query.append(URLQueryItem(name: "before", value: cursor)) }
        return try await decode(JobPage.self, from: send(request("jobs", query: query)).data)
    }

    public func job(id: String) async throws -> Job {
        try await decode(Job.self, from: send(request("jobs/\(id)")).data)
    }

    public func log(id: String, offset: Int) async throws -> LogChunk {
        let (data, response) = try await send(
            request("jobs/\(id)/log", query: [URLQueryItem(name: "offset", value: String(offset))])
        )
        // Header cho biết lần sau đọc từ byte nào. Thiếu header thì tự cộng số byte vừa nhận.
        let next = response.value(forHTTPHeaderField: Header.logNextOffset).flatMap(Int.init)
            ?? offset + data.count
        return LogChunk(data: data, nextOffset: next)
    }

    public func openAPISpec() async throws -> Data {
        try await send(request("openapi.json")).data
    }

    // MARK: - Thao tác (cần API key)

    public func cancel(id: String) async throws -> Job {
        try await decode(Job.self, from: send(request("jobs/\(id)/cancel", method: "POST", needsKey: true)).data)
    }

    public func retry(id: String) async throws -> Job {
        try await decode(Job.self, from: send(request("jobs/\(id)/retry", method: "POST", needsKey: true)).data)
    }

    public func promote(id: String) async throws -> Job {
        try await decode(Job.self, from: send(request("jobs/\(id)/promote", method: "POST", needsKey: true)).data)
    }

    public func startBuild(_ parameters: [String: JSONValue]) async throws -> Job {
        let body = try JSONEncoder().encode(parameters)
        return try await decode(Job.self, from: send(
            request("jobs/build", method: "POST", body: body, needsKey: true)
        ).data)
    }

    // MARK: - Luồng sự kiện SSE (Bài 32)

    public func jobEvents(id: String, lastEventID: String?) -> AsyncThrowingStream<JobStreamEvent, any Error> {
        eventStream(decode: { try JobStreamEvent(frame: $0) }, makeRequest: { [self] in
            // `raw=1`: trộn log vào luồng. Mỗi `id` khi đó là `<seq>/<offset>`.
            var streamRequest = try request("jobs/\(id)/events", query: [URLQueryItem(name: "raw", value: "1")])
            if let lastEventID, !lastEventID.isEmpty {
                // Nối lại: máy chủ phát tiếp từ SAU sự kiện này (cả sự kiện lẫn log)
                streamRequest.setValue(lastEventID, forHTTPHeaderField: Header.lastEventID)
            }
            return streamRequest
        })
    }

    public func statusEvents() -> AsyncThrowingStream<StatusStreamEvent, any Error> {
        eventStream(leading: .connected, decode: { try StatusStreamEvent(frame: $0) }, makeRequest: { [self] in
            var streamRequest = try request("status/events")
            // Không bắt buộc, nhưng có key thì gửi (trong HEADER): máy chủ trả trạng thái theo quyền của key.
            // `EventSource` của trình duyệt không gửi được header nên phải xin token riêng; app thì không cần.
            if let apiKey, !apiKey.isEmpty {
                streamRequest.setValue(apiKey, forHTTPHeaderField: Header.apiKey)
            }
            return streamRequest
        })
    }

    /// Mở một luồng SSE và đọc thành sự kiện có kiểu.
    ///
    /// Việc đọc chạy trong một Task riêng; người dùng stream ngừng đọc (Task của họ bị huỷ, hay bỏ
    /// stream) thì `onTermination` huỷ Task này, URLSession đóng kết nối.
    /// - Parameter leading: sự kiện phát ngay khi máy chủ trả lời 200 (trước mọi frame), nếu có.
    private func eventStream<Event: Sendable>(
        leading: Event? = nil,
        decode: @escaping @Sendable (SSEFrame) throws -> Event,
        makeRequest: @escaping @Sendable () throws -> URLRequest
    ) -> AsyncThrowingStream<Event, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: Event.self)
        let task = Task {
            do {
                var streamRequest = try makeRequest()
                streamRequest.setValue(Header.eventStream, forHTTPHeaderField: Header.accept)
                // Không lấy bản đã lưu (cache) của một luồng sống
                streamRequest.cachePolicy = .reloadIgnoringLocalCacheData
                try await self.readEvents(streamRequest, onOpen: {
                    if let leading { continuation.yield(leading) }
                }, onFrame: { frame in
                    let event: Event
                    do {
                        event = try decode(frame)
                    } catch {
                        throw CIError.decoding(String(describing: error))
                    }
                    continuation.yield(event)
                })
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }

    /// Gửi request luồng, kiểm tra câu trả lời, rồi đưa từng frame cho `onFrame` cho tới khi máy chủ đóng.
    ///
    /// - iOS/macOS: `URLSession.bytes(for:)` trả byte NGAY khi tới, đọc từng byte qua `SSEParser`.
    ///   (Không dùng `.lines`: nó bỏ dòng trống, mà dòng trống là chỗ kết thúc frame.)
    /// - Windows/Linux (`swift test`): FoundationNetworking không có `bytes(for:)`. Bản thay thế đọc HẾT
    ///   câu trả lời rồi mới tách frame: chỉ đúng với luồng có kết thúc, như câu trả lời dựng sẵn trong
    ///   unit test. App thật chỉ chạy trên iOS nên không bao giờ đi đường này.
    private func readEvents(
        _ request: URLRequest,
        onOpen: () -> Void,
        onFrame: (SSEFrame) throws -> Void
    ) async throws {
        var parser = SSEParser()
        #if canImport(Darwin)
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch {
            throw transportError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw CIError.transport(String(localized: "Câu trả lời không phải HTTP."))
        }
        guard (200..<300).contains(http.statusCode) else {
            // Đọc phần thân (lỗi dạng JSON, ngắn) để báo lỗi rõ ràng
            var body = Data()
            do {
                for try await byte in bytes {
                    body.append(byte)
                    if body.count >= 64 * 1024 { break }
                }
            } catch {
                // Đọc dở phần thân thì thôi: vẫn báo lỗi theo mã HTTP
            }
            throw CIError.fromResponse(status: http.statusCode, body: body)
        }
        try checkEventStream(http)
        onOpen()
        do {
            for try await byte in bytes {
                if let frame = parser.push(byte) { try onFrame(frame) }
            }
        } catch let error as CIError {
            throw error
        } catch {
            throw transportError(error)
        }
        #else
        let (data, http) = try await send(request)
        try checkEventStream(http)
        onOpen()
        for frame in parser.push(data) {
            try onFrame(frame)
        }
        #endif
    }

    /// Máy chủ trả 200 nhưng không phải luồng sự kiện (máy chủ cũ trả trang web, proxy chặn…): coi như
    /// không hỗ trợ, để code gọi quay về hỏi định kỳ.
    private func checkEventStream(_ response: HTTPURLResponse) throws {
        let type = response.value(forHTTPHeaderField: Header.contentType) ?? ""
        guard type.lowercased().hasPrefix(Header.eventStream) else { throw CIError.streamingUnsupported }
    }

    // MARK: - Hạ tầng

    /// Tên header HTTP, theo tài liệu API của máy chủ.
    private enum Header {
        static let accept = "Accept"
        static let contentType = "Content-Type"
        static let json = "application/json"
        /// API key cho các thao tác thay đổi dữ liệu (cũng nhận `Authorization: Bearer …`).
        static let apiKey = "X-API-Key"
        /// Byte tiếp theo cần đọc của log.
        static let logNextOffset = "X-Log-Next-Offset"
        /// Kiểu dữ liệu của luồng Server-Sent Events.
        static let eventStream = "text/event-stream"
        /// Nối lại luồng SSE: `id` của sự kiện cuối đã nhận (Bài 32).
        static let lastEventID = "Last-Event-ID"
    }

    /// Dựng một URLRequest. `needsKey`: thao tác thay đổi dữ liệu, bắt buộc có API key.
    private func request(
        _ path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        body: Data? = nil,
        needsKey: Bool = false
    ) throws -> URLRequest {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(Header.json, forHTTPHeaderField: Header.accept)
        if let body {
            request.httpBody = body
            request.setValue(Header.json, forHTTPHeaderField: Header.contentType)
        }
        if needsKey {
            guard let apiKey, !apiKey.isEmpty else { throw CIError.missingAPIKey }
            // Gửi key qua header, KHÔNG BAO GIỜ đặt trong URL (URL hay bị ghi vào log).
            request.setValue(apiKey, forHTTPHeaderField: Header.apiKey)
        }
        return request
    }

    /// Gửi request, chuyển mọi kiểu lỗi về `CIError`.
    private func send(_ request: URLRequest) async throws -> (data: Data, response: HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw transportError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw CIError.transport(String(localized: "Câu trả lời không phải HTTP."))
        }
        guard (200..<300).contains(http.statusCode) else {
            throw CIError.fromResponse(status: http.statusCode, body: data)
        }
        return (data, http)
    }

    /// Lỗi URLSession → `CIError`. Kết nối bị huỷ vì chứng chỉ chưa tin cậy → báo kèm dấu vân tay để
    /// UI hỏi người dùng.
    private func transportError(_ error: any Error) -> CIError {
        if let fingerprint = trustDelegate.takeRejectedFingerprint() {
            return .untrustedCertificate(fingerprint: fingerprint)
        }
        return .transport(error.localizedDescription)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try CIDate.makeDecoder().decode(type, from: data)
        } catch {
            throw CIError.decoding(String(describing: error))
        }
    }
}

/// Dùng khi chưa chọn máy chủ: mọi lệnh đều báo "Chưa chọn máy chủ CI".
public struct UnconfiguredCIAPI: CIAPI {
    public init() {}
    public func health() async throws -> ServerHealth { throw CIError.noServerConfigured }
    public func status() async throws -> ServerStatus { throw CIError.noServerConfigured }
    public func jobs(state: JobState?, before cursor: String?, limit: Int) async throws -> JobPage { throw CIError.noServerConfigured }
    public func job(id: String) async throws -> Job { throw CIError.noServerConfigured }
    public func log(id: String, offset: Int) async throws -> LogChunk { throw CIError.noServerConfigured }
    public func cancel(id: String) async throws -> Job { throw CIError.noServerConfigured }
    public func retry(id: String) async throws -> Job { throw CIError.noServerConfigured }
    public func promote(id: String) async throws -> Job { throw CIError.noServerConfigured }
    public func startBuild(_ parameters: [String: JSONValue]) async throws -> Job { throw CIError.noServerConfigured }
    public func openAPISpec() async throws -> Data { throw CIError.noServerConfigured }
}
