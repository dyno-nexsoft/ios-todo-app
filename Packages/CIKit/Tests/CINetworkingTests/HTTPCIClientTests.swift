import Foundation
import Testing
@testable import CIModels
@testable import CINetworking

/// Giá trị dùng chung giữa nhiều thread, có khoá bảo vệ.
///
/// Dùng `NSLock` thay vì `OSAllocatedUnfairLock` (module `os`, chỉ có trên nền tảng Apple)
/// để test này chạy được cả trên Windows/Linux bằng `swift test` (xem docs/test-tren-windows.md).
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) { self.value = value }

    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        try lock.withLock { try body(&value) }
    }
}

/// "Máy chủ giả" ở tầng URLSession: chặn mọi request và trả câu trả lời dựng sẵn.
///
/// `URLProtocol` là điểm móc của URLSession: đăng ký lớp này vào `protocolClasses`
/// thì URLSession hỏi nó trước khi ra mạng. Nhờ vậy test được `HTTPCIClient` THẬT
/// (dựng URL, header, đọc lỗi…) mà không cần máy chủ hay mạng.
///
/// Mỗi test dùng một tên máy riêng, nên các test chạy song song không lẫn câu trả lời của nhau.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, [String: String], Data)

    private static let handlers = Locked<[String: Handler]>([:])

    static func register(host: String, handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let host = url.host(),
              let handler = Self.handlers.withLock({ $0[host] })
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        do {
            let (status, headers, body) = try handler(request)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// Ghi lại các request đã gửi, an toàn khi nhiều thread cùng ghi.
final class RequestLog: Sendable {
    private let storage = Locked<[URLRequest]>([])
    func append(_ request: URLRequest) { storage.withLock { $0.append(request) } }
    var all: [URLRequest] { storage.withLock { $0 } }
}

/// Body của request đi qua URLProtocol nằm trong `httpBodyStream`, không phải `httpBody`.
private func bodyData(of request: URLRequest) -> Data {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return Data() }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count <= 0 { break }
        data.append(buffer, count: count)
    }
    return data
}

struct HTTPCIClientTests {
    /// Tạo client trỏ tới một máy giả mới, kèm sổ ghi request.
    private func makeClient(
        apiKey: String? = nil,
        handler: @escaping @Sendable (URLRequest) throws -> (Int, [String: String], Data)
    ) -> (HTTPCIClient, RequestLog) {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        let log = RequestLog()
        StubURLProtocol.register(host: host) { request in
            log.append(request)
            return try handler(request)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = HTTPCIClient(
            baseURL: URL(string: "https://\(host)/api/v1")!,
            apiKey: apiKey, pinnedFingerprint: nil, configuration: configuration
        )
        return (client, log)
    }

    private static func json(_ text: String, status: Int = 200) -> (Int, [String: String], Data) {
        (status, ["Content-Type": "application/json"], Data(text.utf8))
    }

    @Test func listsJobsWithQuery() async throws {
        let (client, log) = makeClient { _ in Self.json(JobDecodingTests.sample) }

        let page = try await client.jobs(state: .failed, before: "c-1", limit: 30)

        #expect(page.jobs.count == 2)
        let url = try #require(log.all.first?.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.path() == "/api/v1/jobs")
        #expect(items.contains(URLQueryItem(name: "state", value: "failed")))
        #expect(items.contains(URLQueryItem(name: "before", value: "c-1")))
        #expect(items.contains(URLQueryItem(name: "limit", value: "30")))
        #expect(items.contains(URLQueryItem(name: "fields", value: "summary")))
        // Đọc dữ liệu thì KHÔNG gửi API key
        #expect(log.all.first?.value(forHTTPHeaderField: "X-API-Key") == nil)
    }

    @Test func readsLogOffsetHeader() async throws {
        let (client, log) = makeClient { _ in
            (200, ["Content-Type": "text/plain", "X-Log-Next-Offset": "120"], Data("hello\n".utf8))
        }

        let chunk = try await client.log(id: "j-1", offset: 100)

        #expect(chunk.data == Data("hello\n".utf8))
        #expect(chunk.nextOffset == 120)
        #expect(log.all.first?.url?.query()?.contains("offset=100") == true)
    }

    @Test func sendsAPIKeyHeaderAndBodyForBuild() async throws {
        let (client, log) = makeClient(apiKey: "secret") { _ in
            Self.json(#"{"id":"j-9","state":"queued","action_name":"xcode.build"}"#, status: 202)
        }

        let job = try await client.startBuild(["branch": .string("main")])

        #expect(job.id == "j-9")
        let request = try #require(log.all.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/api/v1/jobs/build")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == "secret")
        // API key chỉ nằm trong header, không bao giờ trong URL
        #expect(request.url?.absoluteString.contains("secret") == false)
        let body = try JSONDecoder().decode([String: JSONValue].self, from: bodyData(of: request))
        #expect(body == ["branch": .string("main")])
    }

    @Test func actionWithoutKeyFailsBeforeSending() async {
        let (client, log) = makeClient { _ in Self.json("{}") }

        await #expect(throws: CIError.missingAPIKey) {
            try await client.cancel(id: "j-1")
        }
        #expect(log.all.isEmpty)   // không có request nào được gửi đi
    }

    @Test func mapsServerErrors() async {
        let (client, _) = makeClient(apiKey: "bad") { _ in
            Self.json(#"{"error":{"code":"auth.invalid","message":"Unknown key."}}"#, status: 401)
        }

        await #expect(throws: CIError.server(status: 401, code: "auth.invalid", message: "Unknown key.")) {
            try await client.retry(id: "j-1")
        }
    }

    @Test func reportsUndecodableData() async {
        let (client, _) = makeClient { _ in Self.json("<html>not json</html>") }

        do {
            _ = try await client.health()
            Issue.record("Lẽ ra phải lỗi")
        } catch let error as CIError {
            guard case .decoding = error else {
                Issue.record("Sai loại lỗi: \(error)")
                return
            }
        } catch {
            Issue.record("Sai loại lỗi: \(error)")
        }
    }
}
