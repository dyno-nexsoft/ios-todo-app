import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 32: log và danh sách job cập nhật qua luồng SSE (máy chủ giả `StreamingCIAPI`), nối lại, quay về hỏi
// định kỳ. Thời gian chờ trước khi nối lại chạy bằng đồng hồ giả (`ManualClock`), như Bài 26.

private func bytes(_ text: String) -> Data {
    Data(text.utf8)
}

private func log(_ chunk: String, id: String) -> JobStreamEvent {
    let parts = JobStreamEvent.parseID(id)
    return JobStreamEvent(kind: .log(chunk: chunk), id: id, seq: parts.seq, logOffset: parts.offset)
}

private func started(id: String = "1/0") -> JobStreamEvent {
    JobStreamEvent(kind: .started(immediate: false), id: id, seq: 1, logOffset: 0)
}

private func finished(id: String) -> JobStreamEvent {
    JobStreamEvent(kind: .finished(state: .succeeded, exitCode: 0), id: id)
}

// MARK: - Log trực tiếp qua SSE (LiveLogHub)

struct LiveLogStreamTests {
    @Test func streamsLogWithoutPolling() async {
        let api = StreamingCIAPI()
        let hub = LiveLogHub(api: api, clock: ManualClock())
        var events = await hub.events(jobID: "j").makeAsyncIterator()
        await eventually { api.jobConnectionCount == 1 }
        let connection = api.jobConnection(0)
        #expect(connection.lastEventID == nil)   // lần đầu: từ đầu

        connection.send(started())
        let reachable = await events.next()
        #expect(reachable == .received(Data()))   // đã kết nối, chưa có chữ
        let line = bytes("dòng 1\n")   // 8 byte: "ò" chiếm 2 byte
        connection.send(log("dòng 1\n", id: "1/\(line.count)"))
        let first = await events.next()
        #expect(first == .received(line))
        connection.send(finished(id: "2/\(line.count)"))
        let last = await events.next()
        #expect(last == .finished)
        let end = await events.next()
        #expect(end == nil)

        #expect(await api.base.logCalls == 0)   // không hỏi định kỳ lần nào
        #expect(await hub.activeFeedCount == 0)
    }

    /// Rớt mạng: báo lỗi, chờ 1 giây, nối lại với `Last-Event-ID` = id cuối. Máy chủ gửi thừa (id cũ)
    /// thì phần log đã có bị bỏ: không dòng nào hiện hai lần, không dòng nào mất.
    @Test func reconnectsWithLastEventIDWithoutDuplicates() async {
        let api = StreamingCIAPI()
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, clock: clock)
        var events = await hub.events(jobID: "j").makeAsyncIterator()
        await eventually { api.jobConnectionCount == 1 }
        api.jobConnection(0).send(log("a\n", id: "1/2"))
        let first = await events.next()
        #expect(first == .received(bytes("a\n")))

        api.jobConnection(0).drop()
        let failure = await events.next()
        guard case .failed(let message)? = failure else {
            Issue.record("Cần sự kiện lỗi, nhận \(String(describing: failure))")
            return
        }
        #expect(message.contains("mất mạng"))

        await clock.waitForSleepers()
        clock.advance(by: .seconds(1))   // lần nối lại đầu tiên chờ 1 giây
        await eventually { api.jobConnectionCount == 2 }
        let again = api.jobConnection(1)
        #expect(again.lastEventID == "1/2")

        again.send(log("a\n", id: "1/2"))   // gửi thừa: đã có
        let recovered = await events.next()
        #expect(recovered == .received(Data()))   // chỉ báo "đọc lại được" (xoá dòng lỗi)
        again.send(log("a\nb\n", id: "1/4"))   // trùng một phần: chỉ lấy "b\n"
        let next = await events.next()
        #expect(next == .received(bytes("b\n")))
        again.send(log("c\n", id: "1/6"))
        let after = await events.next()
        #expect(after == .received(bytes("c\n")))
        #expect(await hub.bufferedByteCount(jobID: "j") == bytes("a\nb\nc\n").count)
    }

    /// Đoạn log đến bị hở (máy chủ đã gửi tới byte 6 mà app mới có 0): đọc bù bằng `api.log`.
    @Test func catchesUpMissingLogWithOneRead() async {
        let api = StreamingCIAPI(base: ScriptedCIAPI(log: "a\nb\nc\n"))
        let hub = LiveLogHub(api: api, clock: ManualClock())
        var events = await hub.events(jobID: "j").makeAsyncIterator()
        await eventually { api.jobConnectionCount == 1 }

        api.jobConnection(0).send(log("c\n", id: "3/6"))
        let caughtUp = await events.next()
        #expect(caughtUp == .received(bytes("a\nb\nc\n")))
        #expect(await api.base.logCalls == 1)

        api.jobConnection(0).send(log("c\nd\n", id: "4/8"))
        let next = await events.next()
        #expect(next == .received(bytes("d\n")))
    }

    /// Máy chủ cũ chưa có `/events` (404): không thử lại, hỏi định kỳ ngay.
    @Test func fallsBackToPollingWhenServerHasNoStream() async {
        let api = StreamingCIAPI(base: ScriptedCIAPI(log: "a\n"))
        api.failNextOpens(1, with: .server(status: 404, code: "http.404", message: "Not Found"))
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        var events = await hub.events(jobID: "j").makeAsyncIterator()

        let first = await events.next()
        #expect(first == .received(bytes("a\n")))
        #expect(await api.base.logCalls == 1)

        await clock.waitForSleepers()   // vòng hỏi định kỳ của Bài 26 đang chờ 2 giây
        await api.base.append("b\n")
        clock.advance(by: .seconds(2))
        let second = await events.next()
        #expect(second == .received(bytes("b\n")))
        #expect(api.jobConnectionCount == 1)   // không mở lại luồng
    }

    /// `CIAPI` không có luồng (bản mặc định, như máy chủ giả của Bài 26): hỏi định kỳ như trước.
    @Test func apiWithoutStreamKeepsPolling() async {
        let api = ScriptedCIAPI(log: "a\n")
        let hub = LiveLogHub(api: api, clock: ManualClock())
        var events = await hub.events(jobID: "j").makeAsyncIterator()
        let first = await events.next()
        #expect(first == .received(bytes("a\n")))
        #expect(await api.logCalls == 1)
    }

    /// Nối hỏng 3 lần liền (giãn 1 s, 2 s): thôi luồng, hỏi định kỳ.
    @Test func fallsBackToPollingAfterRepeatedFailures() async {
        let api = StreamingCIAPI(base: ScriptedCIAPI(log: "a\n"))
        api.failNextOpens(3, with: .transport("mất mạng (giả)"))
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, clock: clock)
        var events = await hub.events(jobID: "j").makeAsyncIterator()

        for (attempt, delay) in [(1, 1), (2, 2)] {
            let failure = await events.next()
            guard case .failed? = failure else {
                Issue.record("Lần \(attempt): cần lỗi, nhận \(String(describing: failure))")
                return
            }
            await clock.waitForSleepers()
            clock.advance(by: .seconds(delay))
        }
        let third = await events.next()
        guard case .failed? = third else {
            Issue.record("Lần 3: cần lỗi, nhận \(String(describing: third))")
            return
        }
        let polled = await events.next()
        #expect(polled == .received(bytes("a\n")))
        #expect(api.jobConnectionCount == 3)
        #expect(await api.base.logCalls == 1)
    }

    /// Người nghe cuối rời đi: kết nối SSE đóng lại, không nối lại.
    @Test func leavingScreenClosesStream() async {
        let api = StreamingCIAPI()
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, clock: clock)
        let stream = await hub.events(jobID: "j")
        let screen = Task {
            for await _ in stream {}
        }
        await eventually { api.jobConnectionCount == 1 }

        screen.cancel()
        await eventually("Kết nối chưa đóng") { api.jobConnection(0).isClosed }
        await eventually { await hub.activeFeedCount == 0 }
        clock.advance(by: .seconds(60))
        await screen.value
        #expect(api.jobConnectionCount == 1)
    }

    /// Lỗi của JOB (sự kiện `error`, job vẫn chạy) không phải lỗi kết nối: không hiện thành dòng báo lỗi.
    @Test func jobErrorEventIsNotAConnectionError() async {
        let api = StreamingCIAPI()
        let hub = LiveLogHub(api: api, clock: ManualClock())
        var events = await hub.events(jobID: "j").makeAsyncIterator()
        await eventually { api.jobConnectionCount == 1 }
        api.jobConnection(0).send(JobStreamEvent(kind: .error(message: "disk almost full"), id: "1/0"))
        api.jobConnection(0).send(log("a\n", id: "1/2"))
        let first = await events.next()
        #expect(first == .received(Data()))
        let second = await events.next()
        #expect(second == .received(bytes("a\n")))
    }
}

// MARK: - Danh sách job và tab Máy chủ qua luồng trạng thái

@MainActor
struct StatusStreamViewModelTests {
    private func job(_ number: Int, _ state: JobState) -> Job {
        Job(id: "j-\(number)", state: state, runNumber: number)
    }

    @Test func jobListAppliesStreamedChanges() async {
        let api = StreamingCIAPI()
        await api.base.setJobs([job(108, .running), job(107, .failed)])
        let model = JobsViewModel(api: api)
        await model.load()
        let follower = Task { await model.followServerEvents(clock: ManualClock()) }
        await eventually { api.statusConnectionCount == 1 }
        let connection = api.statusConnection(0)

        connection.send(.connected)
        await eventually { model.isLive }
        connection.send(.jobUpsert(job(108, .succeeded)))
        await eventually { model.jobs.first?.state == .succeeded }
        connection.send(.jobUpsert(job(109, .queued)))   // job mới → lên đầu
        await eventually { model.jobs.map(\.id) == ["j-109", "j-108", "j-107"] }
        connection.send(.jobRemoved(id: "j-107"))
        await eventually { model.jobs.map(\.id) == ["j-109", "j-108"] }
        connection.send(.jobUpsert(job(50, .succeeded)))   // job cũ ở trang chưa tải: bỏ qua
        connection.send(.status(ServerStatus(running: [], queued: [])))
        connection.send(.jobUpsert(job(110, .running)))
        await eventually { model.jobs.count == 3 }
        #expect(model.jobs.map(\.id) == ["j-110", "j-109", "j-108"])

        follower.cancel()   // rời màn hình
        await follower.value
        #expect(connection.isClosed)
        #expect(!model.isLive)
    }

    /// Luồng trạng thái không phát lại: rớt rồi nối lại thì tải lại trang đầu.
    @Test func reconnectReloadsJobList() async {
        let api = StreamingCIAPI()
        await api.base.setJobs([job(108, .running)])
        let model = JobsViewModel(api: api)
        await model.load()
        let clock = ManualClock()
        let follower = Task { await model.followServerEvents(clock: clock) }
        await eventually { api.statusConnectionCount == 1 }
        api.statusConnection(0).send(.connected)
        await eventually { model.isLive }

        api.statusConnection(0).drop()
        await eventually { !model.isLive }
        await api.base.setJobs([job(109, .queued), job(108, .succeeded)])   // đổi trong lúc rớt
        await clock.waitForSleepers()
        clock.advance(by: .seconds(1))
        await eventually { api.statusConnectionCount == 2 }
        api.statusConnection(1).send(.connected)
        await eventually { model.jobs.map(\.id) == ["j-109", "j-108"] }
        #expect(model.jobs.last?.state == .succeeded)
        follower.cancel()
        await follower.value
    }

    /// Sự kiện đến trong lúc đang tải lại không bị trang (cũ hơn) tải về ghi đè.
    @Test func eventDuringRefreshIsNotLost() async {
        let api = StreamingCIAPI()
        await api.base.setJobs([job(108, .running)])
        let model = JobsViewModel(api: api)
        await model.load()
        let follower = Task { await model.followServerEvents(clock: ManualClock()) }
        await eventually { api.statusConnectionCount == 1 }
        api.statusConnection(0).send(.connected)
        await eventually { model.isLive }

        await api.base.holdJobsRequests()
        let refresh = Task { await model.refreshHead() }
        await eventually { await api.base.heldJobsRequestCount == 1 }
        api.statusConnection(0).send(.jobUpsert(job(108, .succeeded)))
        await eventually { model.jobs.first?.state == .succeeded }
        await api.base.releaseHeldJobsRequests()   // trang trả về vẫn ghi "running" (đã cũ)
        await refresh.value
        #expect(model.jobs.first?.state == .succeeded)
        follower.cancel()
        await follower.value
    }

    /// Đổi tab rồi quay lại: job tạo trong lúc vắng mặt (luồng đã đóng nên không có sự kiện) hiện ngay,
    /// không phải chờ hết chu kỳ tự làm mới. Lỗi thấy khi thử với máy chủ thật: bấm Build ở tab Build,
    /// về tab Job thì chưa thấy job mới.
    @Test func returningToListCatchesUpImmediately() async {
        let api = StreamingCIAPI()
        await api.base.setJobs([job(108, .succeeded)])
        let model = JobsViewModel(api: api)
        await model.load()
        await api.base.setJobs([job(110, .running), job(109, .failed), job(108, .succeeded)])

        let clock = ManualClock()   // không tua: chu kỳ 5 giây chưa tới
        let updates = Task { await model.keepUpdated(every: .seconds(5), catchUp: true, clock: clock) }
        await eventually { model.jobs.map(\.id) == ["j-110", "j-109", "j-108"] }
        updates.cancel()
        await updates.value
    }

    /// Máy chủ cũ không có luồng: thôi nghe, danh sách vẫn tự làm mới mỗi chu kỳ như trước.
    @Test func oldServerKeepsPeriodicRefresh() async {
        let api = StreamingCIAPI()
        api.failNextOpens(1, with: .server(status: 404, code: "http.404", message: "Not Found"))
        let model = JobsViewModel(api: api)
        await model.followServerEvents(clock: ManualClock())   // trả về ngay, không thử lại
        #expect(!model.isLive)
        #expect(api.statusConnectionCount == 1)

        let clock = ManualClock()
        let refresher = Task { await model.refreshPeriodically(every: .seconds(5), clock: clock) }
        await clock.waitForSleepers()
        clock.advance(by: .seconds(5))
        await eventually { await api.base.jobsCalls == 1 }
        refresher.cancel()
        await refresher.value
    }

    /// Luồng đang chạy: tự làm mới thưa ra (30 giây thay vì 5), chỉ để dự phòng.
    @Test func liveStreamSlowsBackupRefresh() async {
        let api = StreamingCIAPI()
        let model = JobsViewModel(api: api)
        let follower = Task { await model.followServerEvents(clock: ManualClock()) }
        await eventually { api.statusConnectionCount == 1 }
        api.statusConnection(0).send(.connected)
        await eventually { model.isLive }

        let clock = ManualClock()
        let refresher = Task { await model.refreshPeriodically(every: .seconds(5), clock: clock) }
        await clock.waitForSleepers()
        clock.advance(by: .seconds(5))
        for _ in 0..<1_000 {
            await Task.yield()
        }
        #expect(await api.base.jobsCalls == 0)
        clock.advance(by: .seconds(25))
        await eventually { await api.base.jobsCalls == 1 }
        refresher.cancel()
        follower.cancel()
        await refresher.value
        await follower.value
    }

    @Test func statusTabAppliesStreamedQueue() async {
        let api = StreamingCIAPI()
        let model = StatusViewModel(api: api)
        let follower = Task { await model.followServerEvents(clock: ManualClock()) }
        await eventually { api.statusConnectionCount == 1 }
        api.statusConnection(0).send(.connected)
        let queue = ServerStatus(running: [job(108, .running)], queued: [job(109, .queued)])
        api.statusConnection(0).send(.status(queue))
        await eventually { model.status == queue }
        #expect(model.isLive)
        follower.cancel()
        await follower.value
    }
}

// MARK: - Giãn cách nối lại

struct RetryBackoffTests {
    @Test func doublesUpToMaximumThenResets() {
        var backoff = RetryBackoff(first: .seconds(1), maximum: .seconds(30))
        let delays = (0..<7).map { _ in backoff.nextDelay() }
        #expect(delays == [1, 2, 4, 8, 16, 30, 30].map { Duration.seconds($0) })
        backoff.reset()
        #expect(backoff.nextDelay() == .seconds(1))
    }
}
