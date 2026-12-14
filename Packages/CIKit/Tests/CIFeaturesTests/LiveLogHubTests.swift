import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking
@testable import CIShared

// Bài 26: log trực tiếp (AsyncStream + actor). Chu kỳ đọc log chạy bằng đồng hồ giả (`ManualClock`), máy
// chủ là `ScriptedCIAPI` (trả lời ngay): không test nào chờ thời gian thật, kết quả luôn như nhau.

private func bytes(_ text: String) -> Data {
    Data(text.utf8)
}

// MARK: - Log trực tiếp (LiveLogHub: AsyncStream + actor)

struct LiveLogHubTests {
    @Test func streamsNewPartsUntilJobFinishes() async {
        let api = ScriptedCIAPI(log: "dòng 1\n")
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        var events = await hub.events(jobID: "j").makeAsyncIterator()

        let first = await events.next()
        #expect(first == .received(bytes("dòng 1\n")))

        await clock.waitForSleepers()   // vòng đọc đang chờ chu kỳ 2 giây
        await api.append("dòng 2\n")
        clock.advance(by: .seconds(2))
        let second = await events.next()
        #expect(second == .received(bytes("dòng 2\n")))

        await clock.waitForSleepers()
        await api.append("✅ Succeeded\n")
        await api.setState(.succeeded)
        clock.advance(by: .seconds(2))
        let third = await events.next()
        #expect(third == .received(bytes("✅ Succeeded\n")))

        // Lần đọc kế tiếp không có gì mới → hỏi trạng thái job → đã xong → đọc lần cuối → kết thúc
        await clock.waitForSleepers()
        clock.advance(by: .seconds(2))
        let last = await events.next()
        #expect(last == .finished)
        let end = await events.next()
        #expect(end == nil)
        #expect(await hub.activeFeedCount == 0)
    }

    /// Hai màn hình cùng xem một job: một vòng đọc, người đến sau được phát lại phần đã đọc.
    @Test func screensShareOnePollingLoop() async {
        let api = ScriptedCIAPI(log: "a\nb\n")
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        var detail = await hub.events(jobID: "j").makeAsyncIterator()
        let firstDetail = await detail.next()
        #expect(firstDetail == .received(bytes("a\nb\n")))
        await clock.waitForSleepers()

        var logScreen = await hub.events(jobID: "j").makeAsyncIterator()
        let replay = await logScreen.next()
        #expect(replay == .received(bytes("a\nb\n")))
        #expect(await api.logCalls == 1)   // người nghe thứ hai không làm hỏi máy chủ thêm

        await api.append("c\n")
        clock.advance(by: .seconds(2))
        let nextDetail = await detail.next()
        let nextLogScreen = await logScreen.next()
        #expect(nextDetail == .received(bytes("c\n")))
        #expect(nextLogScreen == .received(bytes("c\n")))
        #expect(await api.logCalls == 2)
    }

    /// Lỗi mạng không làm dừng log trực tiếp: báo lỗi, chờ một chu kỳ rồi đọc lại.
    @Test func keepsFollowingAfterTransientError() async {
        let api = ScriptedCIAPI(log: "a\n")
        await api.failNextLogReads(1)
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        var events = await hub.events(jobID: "j").makeAsyncIterator()

        let failure = await events.next()
        guard case .failed(let message)? = failure else {
            Issue.record("Cần sự kiện lỗi, nhận được \(String(describing: failure))")
            return
        }
        #expect(message.contains("mất mạng"))

        await clock.waitForSleepers()
        clock.advance(by: .seconds(2))
        let recovered = await events.next()
        #expect(recovered == .received(bytes("a\n")))
    }

    /// Job đã xong khi mở: đọc một lần rồi kết thúc, không hỏi lại máy chủ.
    @Test func readsFinishedJobOnce() async {
        let api = ScriptedCIAPI(log: "xong\n", state: .succeeded)
        let hub = LiveLogHub(api: api, clock: ManualClock())
        var events = await hub.events(jobID: "j", alreadyFinished: true).makeAsyncIterator()

        let only = await events.next()
        #expect(only == .received(bytes("xong\n")))
        let end = await events.next()
        #expect(end == nil)
        #expect(await api.logCalls == 1)
    }

    /// Người nghe cuối cùng rời đi (Task bị huỷ): `onTermination` báo hub, vòng đọc dừng hẳn.
    @Test func stopsPollingWhenLastListenerLeaves() async {
        let api = ScriptedCIAPI(log: "a\n")
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)
        let stream = await hub.events(jobID: "j")
        let screen = Task {
            for await _ in stream {}
        }
        await clock.waitForSleepers()

        screen.cancel()   // như SwiftUI huỷ `.task` khi rời màn hình
        await eventually("Vòng đọc chưa dừng") { await hub.activeFeedCount == 0 }
        #expect(clock.pendingSleeperCount == 0)   // lần chờ đồng hồ đã bị huỷ

        clock.advance(by: .seconds(10))
        await screen.value
        #expect(await api.logCalls == 1)
    }

    /// Reentrancy: lời gọi máy chủ của feed CŨ trả về sau khi đã có feed MỚI cho cùng job.
    /// Feed cũ không được ghi vào feed mới (nếu ghi, log sẽ bị lặp lại).
    @Test func staleRequestDoesNotTouchNewFeed() async {
        let api = ScriptedCIAPI()
        await api.holdLogRequests()
        let clock = ManualClock()
        let hub = LiveLogHub(api: api, interval: .seconds(2), clock: clock)

        // Màn thứ nhất mở rồi đóng trong lúc lời gọi đầu tiên còn chờ máy chủ
        let first = await hub.events(jobID: "j")
        let firstScreen = Task {
            for await _ in first {}
        }
        await eventually { await api.heldRequestCount == 1 }
        firstScreen.cancel()
        await eventually { await hub.activeFeedCount == 0 }

        // Màn thứ hai mở: feed mới, lời gọi mới
        var second = await hub.events(jobID: "j").makeAsyncIterator()
        await eventually { await api.heldRequestCount == 2 }

        await api.append("dòng 1\n")
        await api.releaseHeldRequests()   // CẢ HAI lời gọi cùng trả về "dòng 1"
        let event = await second.next()
        #expect(event == .received(bytes("dòng 1\n")))

        await clock.waitForSleepers()   // feed mới đã xử lý xong và đang chờ chu kỳ sau
        await eventually { await api.finishedLogCalls == 2 }
        for _ in 0..<1_000 {
            await Task.yield()   // cho lời gọi cũ (nếu có lỗi) cơ hội ghi nhầm vào feed mới
        }
        #expect(await hub.bufferedByteCount(jobID: "j") == bytes("dòng 1\n").count)
    }

    /// Log quá dài: chỉ giữ phần cuối để phát lại, cắt ở đầu một dòng.
    @Test func trimsReplayBufferAtLineStart() async {
        let api = ScriptedCIAPI(log: "dòng một\ndòng hai\ndòng ba\n", state: .succeeded)
        let hub = LiveLogHub(api: api, clock: ManualClock(), maxBufferedBytes: 20)
        var follower = await hub.events(jobID: "j").makeAsyncIterator()
        _ = await follower.next()
        await eventually { await hub.bufferedByteCount(jobID: "j") != nil }
        // 31 byte, giữ tối đa 20: bỏ 11 byte đầu rồi bỏ tiếp tới hết dòng đang dở ("dòng một\n")
        let kept = await hub.bufferedByteCount(jobID: "j")
        #expect(kept == bytes("dòng hai\ndòng ba\n").count)

        var late = await hub.events(jobID: "j").makeAsyncIterator()
        let replay = await late.next()
        #expect(replay == .received(bytes("dòng hai\ndòng ba\n")))
    }
}
