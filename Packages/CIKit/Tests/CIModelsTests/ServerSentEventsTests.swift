import Foundation
import Testing
@testable import CIModels

// Bài 32: bộ đọc SSE. Chạy được trên Windows/Linux: không có mạng, chỉ đưa byte vào và xem frame ra.

private func frames(_ text: String) -> [SSEFrame] {
    var parser = SSEParser()
    return parser.push(Array(text.utf8))
}

struct SSEParserTests {
    @Test func parsesServerExample() {
        let stream = """
        id: 1/0
        event: started
        data: {"seq":1,"type":"started","at":"2026-12-15T03:00:00.000Z","immediate":false}

        id: 1/2048
        event: log
        data: {"chunk":"Resolving dependencies...\\n","offset":2048}

        : keepalive

        id: 2/9120
        event: finished
        data: {"seq":2,"type":"finished","at":"2026-12-15T03:12:41.000Z","state":"succeeded","exit_code":0}


        """
        let result = frames(stream)
        #expect(result.map(\.event) == ["started", "log", "finished"])
        #expect(result.map(\.id) == ["1/0", "1/2048", "2/9120"])
        #expect(result[1].data == #"{"chunk":"Resolving dependencies...\n","offset":2048}"#)
    }

    @Test func joinsMultipleDataLinesWithNewline() {
        let result = frames("data: dòng 1\ndata: dòng 2\ndata\n\n")
        #expect(result == [SSEFrame(data: "dòng 1\ndòng 2\n")])
    }

    @Test func defaultsEventNameToMessage() {
        #expect(frames("data: a\n\n").first?.event == "message")
    }

    /// Chỉ bỏ MỘT dấu cách sau dấu `:`. Dòng không có `:` thì cả dòng là tên.
    @Test func stripsOnlyOneSpaceAfterColon() {
        #expect(frames("data:  hai cách\n\n").first?.data == " hai cách")
        #expect(frames("data:không cách\n\n").first?.data == "không cách")
        #expect(frames("data\n\n").first?.data == "")
    }

    @Test func acceptsCRLFAndCRLineEndings() {
        #expect(frames("event: a\r\ndata: 1\r\n\r\n") == [SSEFrame(event: "a", data: "1")])
        #expect(frames("event: b\rdata: 2\r\r") == [SSEFrame(event: "b", data: "2")])
        // CRLF bị cắt đôi giữa hai gói mạng vẫn là MỘT lần xuống dòng
        var parser = SSEParser()
        #expect(parser.push(Array("data: x\r".utf8)).isEmpty)
        #expect(parser.push(Array("\n\r\n".utf8)) == [SSEFrame(data: "x")])
    }

    @Test func ignoresCommentsAndUnknownFields() {
        #expect(frames(": keepalive\n\n").isEmpty)
        #expect(frames("foo: bar\ndata: a\n\n") == [SSEFrame(data: "a")])
    }

    /// Frame không có `data:` thì không phát, nhưng `id:` vẫn được nhớ để nối lại.
    @Test func frameWithoutDataOnlyUpdatesLastEventID() {
        var parser = SSEParser()
        #expect(parser.push(Array("id: 5\nevent: ping\n\n".utf8)).isEmpty)
        #expect(parser.lastEventID == "5")
        // Frame sau không có `id:`: frame không mang id, mã để nối lại vẫn là 5
        let next = parser.push(Array("data: a\n\n".utf8))
        #expect(next == [SSEFrame(data: "a", id: nil)])
        #expect(parser.lastEventID == "5")
    }

    /// Byte đến lẻ tẻ (từng byte một, như qua mạng chậm) cho ra đúng các frame như đến một lần.
    @Test func sameFramesWhenBytesArriveOneByOne() {
        let text = "id: 1\nevent: status\ndata: {\"line\":\"▶ Bắt đầu\"}\n\nid: 2\ndata: b\n\n"
        var parser = SSEParser()
        var oneByOne: [SSEFrame] = []
        for byte in Array(text.utf8) {
            if let frame = parser.push(byte) { oneByOne.append(frame) }
        }
        #expect(oneByOne == frames(text))
        #expect(oneByOne.count == 2)
        #expect(oneByOne.first?.data == "{\"line\":\"▶ Bắt đầu\"}")   // chữ UTF-8 nhiều byte không bị cắt
    }

    @Test func dropsUnfinishedFrameAtEndOfStream() {
        #expect(frames("data: a\n\ndata: dở dang\n").map(\.data) == ["a"])
    }

    @Test func skipsByteOrderMarkAtStart() {
        var parser = SSEParser()
        let bytes: [UInt8] = [0xEF, 0xBB, 0xBF] + Array("data: a\n\n".utf8)
        #expect(parser.push(bytes) == [SSEFrame(data: "a")])
    }

    @Test func readsRetryOnlyWhenDigits() {
        var parser = SSEParser()
        _ = parser.push(Array("retry: 3000\n\nretry: 5s\n\n".utf8))
        #expect(parser.retryMilliseconds == 3_000)
    }

    @Test func ignoresIDContainingNull() {
        var parser = SSEParser()
        _ = parser.push(Array("id: 1\n\nid: 2\u{0}x\ndata: a\n\n".utf8))
        #expect(parser.lastEventID == "1")
    }
}

struct StreamEventDecodingTests {
    @Test func decodesEveryJobEventType() throws {
        func event(_ name: String, _ data: String, id: String? = nil) throws -> JobStreamEvent {
            try JobStreamEvent(frame: SSEFrame(event: name, data: data, id: id))
        }
        #expect(try event("queued", #"{"seq":1,"position":3}"#).kind == .queued(position: 3))
        #expect(try event("started", #"{"seq":2,"immediate":true}"#).kind == .started(immediate: true))
        #expect(try event("promoted", #"{"seq":3}"#).kind == .promoted)
        #expect(try event("status", #"{"seq":4,"line":"▶ Building"}"#).kind == .status(line: "▶ Building"))
        #expect(try event("error", #"{"seq":5,"message":"disk full"}"#).kind == .error(message: "disk full"))
        let finished = try event("finished", #"{"seq":6,"state":"failed","exit_code":65}"#, id: "6/9120")
        #expect(finished.kind == .finished(state: .failed, exitCode: 65))
        #expect(finished.seq == 6)
        #expect(finished.logOffset == 9_120)
    }

    /// `log` không có `seq` trong data: lấy `seq` và vị trí byte từ `id`.
    @Test func logEventTakesSeqAndOffsetFromID() throws {
        let log = try JobStreamEvent(frame: SSEFrame(event: "log", data: #"{"chunk":"a\n","offset":2048}"#, id: "1/2048"))
        #expect(log.kind == .log(chunk: "a\n"))
        #expect(log.seq == 1)
        #expect(log.logOffset == 2_048)
        // Không có id: dùng `offset` của data
        let bare = try JobStreamEvent(frame: SSEFrame(event: "log", data: #"{"chunk":"b","offset":7}"#))
        #expect(bare.logOffset == 7)
    }

    @Test func keepsUnknownEventTypes() throws {
        let event = try JobStreamEvent(frame: SSEFrame(event: "paused", data: "{}"))
        #expect(event.kind == .unknown("paused"))
    }

    @Test func throwsOnBrokenJSONOfKnownType() {
        #expect(throws: (any Error).self) {
            try JobStreamEvent(frame: SSEFrame(event: "log", data: "không phải JSON"))
        }
    }

    @Test func decodesStatusStream() throws {
        let upsert = try StatusStreamEvent(frame: SSEFrame(
            event: "job_upsert",
            data: #"{"id":"j-1","state":"running","created_at":"2026-12-15T03:00:00.000Z"}"#,
            id: "0"
        ))
        guard case .jobUpsert(let job) = upsert else {
            Issue.record("Cần job_upsert, nhận \(upsert)")
            return
        }
        #expect(job.id == "j-1")
        #expect(job.state == .running)
        #expect(try StatusStreamEvent(frame: SSEFrame(event: "job_removed", data: #"{"id":"j-2"}"#)) == .jobRemoved(id: "j-2"))
        #expect(try StatusStreamEvent(frame: SSEFrame(event: "status", data: #"{"running":[],"queued":[]}"#))
            == .status(ServerStatus(running: [], queued: [])))
        #expect(try StatusStreamEvent(frame: SSEFrame(event: "notifications", data: "{}")) == .ignored("notifications"))
        #expect(try StatusStreamEvent(frame: SSEFrame(event: "changed", data: #"{"topic":"audit"}"#)) == .ignored("changed"))
    }
}

/// Áp sự kiện `job_upsert` / `job_removed` của luồng trạng thái vào danh sách (Bài 32).
struct JobListUpsertTests {
    private func job(_ number: Int, _ state: JobState) -> Job {
        Job(id: "j-\(number)", state: state, runNumber: number)
    }

    @Test func replacesInPlace() {
        let list = [job(3, .running), job(2, .failed), job(1, .succeeded)]
        let updated = JobList.upsert(job(2, .succeeded), into: list, filter: nil)
        #expect(updated.map(\.id) == ["j-3", "j-2", "j-1"])
        #expect(updated[1].state == .succeeded)
    }

    @Test func insertsNewestOnTopAndSkipsOlderUnknownJobs() {
        let list = [job(3, .running), job(2, .failed)]
        #expect(JobList.upsert(job(4, .queued), into: list, filter: nil).map(\.id) == ["j-4", "j-3", "j-2"])
        // Job cũ chưa có trong danh sách: nằm ở trang chưa tải, không chen vào đầu
        #expect(JobList.upsert(job(1, .running), into: list, filter: nil) == list)
        #expect(JobList.upsert(job(1, .running), into: [], filter: nil).map(\.id) == ["j-1"])
    }

    /// Danh sách đã lọc (chỉ job lỗi): job đổi sang trạng thái khác thì ra khỏi danh sách.
    @Test func respectsServerFilter() {
        let failedOnly = [job(3, .failed), job(2, .failed)]
        #expect(JobList.upsert(job(3, .succeeded), into: failedOnly, filter: .failed).map(\.id) == ["j-2"])
        #expect(JobList.upsert(job(4, .running), into: failedOnly, filter: .failed) == failedOnly)
        #expect(JobList.upsert(job(4, .failed), into: failedOnly, filter: .failed).map(\.id) == ["j-4", "j-3", "j-2"])
    }

    @Test func removesByID() {
        #expect(JobList.remove(id: "j-2", from: [job(3, .running), job(2, .failed)]).map(\.id) == ["j-3"])
    }
}
