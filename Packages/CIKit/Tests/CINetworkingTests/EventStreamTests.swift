import Foundation
import Testing
@testable import CIModels
@testable import CINetworking

// Bài 32: luồng SSE của `HTTPCIClient` (qua `StubURLProtocol`, không cần mạng) và của `DemoCIServer`.
//
// Trên Windows/Linux `HTTPCIClient` đọc hết câu trả lời rồi mới tách frame (FoundationNetworking không có
// `bytes(for:)`); trên iOS/macOS nó đọc từng byte. Câu trả lời dựng sẵn ở đây có kết thúc, nên cả hai
// đường cho cùng kết quả: test kiểm URL, header, mã lỗi và cách đọc frame.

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

private func eventStream(_ text: String) -> (Int, [String: String], Data) {
    (200, ["Content-Type": "text/event-stream; charset=utf-8"], Data(text.utf8))
}

private func collect<Event>(_ stream: AsyncThrowingStream<Event, any Error>) async throws -> [Event] {
    var events: [Event] = []
    for try await event in stream {
        events.append(event)
    }
    return events
}

private let jobStream = """
id: 1/0
event: started
data: {"seq":1,"type":"started","at":"2026-12-15T03:00:00.000Z","immediate":false}

id: 1/26
event: log
data: {"chunk":"Resolving dependencies...\\n","offset":26}

: keepalive

id: 2/26
event: finished
data: {"seq":2,"type":"finished","at":"2026-12-15T03:12:41.000Z","state":"succeeded","exit_code":0}


"""

struct HTTPEventStreamTests {
    @Test func readsJobStreamAndSendsLastEventID() async throws {
        let (client, log) = makeClient(apiKey: "secret") { _ in eventStream(jobStream) }

        let events = try await collect(client.jobEvents(id: "j-1", lastEventID: "1/0"))

        #expect(events.map(\.kind) == [
            .started(immediate: false),
            .log(chunk: "Resolving dependencies...\n"),
            .finished(state: .succeeded, exitCode: 0),
        ])
        #expect(events.map(\.id) == ["1/0", "1/26", "2/26"])
        #expect(events[1].logOffset == 26)
        let request = try #require(log.all.first)
        let url = try #require(request.url)
        #expect(url.path() == "/api/v1/jobs/j-1/events")
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems == [URLQueryItem(name: "raw", value: "1")])
        #expect(request.value(forHTTPHeaderField: "Last-Event-ID") == "1/0")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
        // Luồng job là dữ liệu công khai: không gửi API key
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == nil)
    }

    @Test func firstConnectionSendsNoLastEventID() async throws {
        let (client, log) = makeClient { _ in eventStream("") }
        _ = try await collect(client.jobEvents(id: "j-1", lastEventID: nil))
        #expect(log.all.first?.value(forHTTPHeaderField: "Last-Event-ID") == nil)
    }

    @Test func statusStreamStartsWithConnectedAndSendsKeyInHeader() async throws {
        let body = """
        id: 0
        event: job_upsert
        data: {"id":"j-9","state":"queued"}

        id: 0
        event: notifications
        data: {}


        """
        let (client, log) = makeClient(apiKey: "secret") { _ in eventStream(body) }

        let events = try await collect(client.statusEvents())

        #expect(events == [.connected, .jobUpsert(Job(id: "j-9", state: .queued)), .ignored("notifications")])
        let request = try #require(log.all.first)
        #expect(request.url?.path() == "/api/v1/status/events")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == "secret")
        #expect(request.url?.absoluteString.contains("secret") == false)   // key không bao giờ trong URL
    }

    /// Máy chủ cũ: không có đường dẫn `/events` → 404 → code gọi quay về hỏi định kỳ.
    @Test func oldServerMeansStreamUnavailable() async {
        let (client, _) = makeClient { _ in
            (404, ["Content-Type": "application/json"], Data(#"{"error":{"code":"route.unknown","message":"No such route."}}"#.utf8))
        }
        do {
            _ = try await collect(client.jobEvents(id: "j-1", lastEventID: nil))
            Issue.record("Lẽ ra phải lỗi")
        } catch let error as CIError {
            #expect(error == .server(status: 404, code: "route.unknown", message: "No such route."))
            #expect(error.meansStreamUnavailable)
        } catch {
            Issue.record("Sai loại lỗi: \(error)")
        }
    }

    /// Trả 200 nhưng không phải luồng sự kiện (proxy, trang web): cũng coi là không hỗ trợ.
    @Test func wrongContentTypeIsUnsupported() async {
        let (client, _) = makeClient { _ in (200, ["Content-Type": "text/html"], Data("<html></html>".utf8)) }
        await #expect(throws: CIError.streamingUnsupported) {
            _ = try await collect(client.statusEvents())
        }
    }

    @Test func brokenFrameEndsStreamWithDecodingError() async {
        let (client, _) = makeClient { _ in eventStream("event: log\ndata: không phải JSON\n\n") }
        do {
            _ = try await collect(client.jobEvents(id: "j-1", lastEventID: nil))
            Issue.record("Lẽ ra phải lỗi")
        } catch let error as CIError {
            guard case .decoding = error else {
                Issue.record("Sai loại lỗi: \(error)")
                return
            }
            #expect(error.meansStreamUnavailable)
        } catch {
            Issue.record("Sai loại lỗi: \(error)")
        }
    }

    @Test func transportErrorIsWorthRetrying() {
        #expect(!CIError.transport("mất mạng").meansStreamUnavailable)
        #expect(!CIError.server(status: 503, code: "x", message: "busy").meansStreamUnavailable)
    }
}

/// Máy chủ giả lập phát luồng (Bài 32). Mỗi lời gọi chờ 120 ms như mạng thật, nên chỉ thử những luồng
/// kết thúc nhanh: job đã xong, và sự kiện đầu của luồng trạng thái.
struct DemoEventStreamTests {
    @Test func finishedJobStreamsWholeLogThenCloses() async throws {
        let server = DemoCIServer()
        let events = try await collect(server.jobEvents(id: "j-demo-103", lastEventID: nil))
        let log = DemoCIServer.sampleLogs()["j-demo-103"] ?? ""

        #expect(events.map(\.kind) == [
            .started(immediate: false),
            .log(chunk: log),
            .finished(state: .succeeded, exitCode: 0),
        ])
        #expect(events.last?.id == "2/\(log.utf8.count)")
    }

    /// Nối lại với `<seq>/<offset>`: không có `started` nữa, log tiếp từ đúng byte đó.
    @Test func resumesFromLastEventID() async throws {
        let server = DemoCIServer()
        let events = try await collect(server.jobEvents(id: "j-demo-103", lastEventID: "1/10"))
        let log = Data((DemoCIServer.sampleLogs()["j-demo-103"] ?? "").utf8)

        #expect(events.map(\.kind) == [
            .log(chunk: String(decoding: log.subdata(in: 10..<log.count), as: UTF8.self)),
            .finished(state: .succeeded, exitCode: 0),
        ])
    }

    @Test func unknownJobIsNotFound() async {
        await #expect(throws: CIError.server(status: 404, code: "job.unknown", message: "Job `j-x` not found.")) {
            _ = try await collect(DemoCIServer().jobEvents(id: "j-x", lastEventID: nil))
        }
    }

    @Test func statusStreamStartsWithConnected() async throws {
        var iterator = DemoCIServer().statusEvents().makeAsyncIterator()
        let first = try await iterator.next()
        #expect(first == .connected)
    }

    @Test func offlineDemoFailsLikeNoNetwork() async {
        let server = DemoCIServer(isOffline: true)
        do {
            _ = try await collect(server.statusEvents())
            Issue.record("Lẽ ra phải lỗi")
        } catch let error as CIError {
            guard case .transport = error else {
                Issue.record("Sai loại lỗi: \(error)")
                return
            }
            #expect(!error.meansStreamUnavailable)   // mất mạng: thử lại sau
        } catch {
            Issue.record("Sai loại lỗi: \(error)")
        }
    }
}
