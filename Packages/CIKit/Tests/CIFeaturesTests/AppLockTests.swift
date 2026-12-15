import Foundation
import Testing
@testable import CIFeatures
@testable import CIShared

// Bài 10: khoá app bằng Face ID. Face ID thật (LAContext) không chạy được trong unit test, nên
// test dùng `FakeAuthenticator`. Toàn logic thuần nên chạy được cả bằng `swift test` trên Windows.

/// Công tắc "Khoá bằng Face ID" giả: test đổi `isOn` thay cho người dùng bấm trong Cài đặt.
@MainActor
private final class LockSwitch {
    var isOn: Bool

    init(_ isOn: Bool) {
        self.isOn = isOn
    }
}

@MainActor
struct AppLockTests {
    private func makeLock(
        enabled: Bool = true,
        _ results: [AuthenticationResult] = [.success]
    ) -> (AppLock, FakeAuthenticator, LockSwitch) {
        let fake = FakeAuthenticator(results: results)
        let toggle = LockSwitch(enabled)
        let lock = AppLock(authenticator: fake) { toggle.isOn }
        return (lock, fake, toggle)
    }

    /// Mở app khi công tắc đang bật: khoá ngay, không lộ nội dung lúc khởi động.
    @Test func startsLockedOnlyWhenEnabled() {
        #expect(makeLock(enabled: true).0.isLocked)
        #expect(!makeLock(enabled: false).0.isLocked)
        #expect(!makeLock(enabled: false).0.hidesContent)
    }

    /// Công tắc tắt (mặc định): rời app không che, không khoá gì.
    @Test func doesNothingWhenDisabled() {
        let (lock, _, _) = makeLock(enabled: false)
        lock.sceneBecameInactive()
        lock.sceneEnteredBackground()
        #expect(!lock.hidesContent)
        lock.sceneBecameActive()
        #expect(!lock.isLocked)
    }

    /// `.inactive` (trình chuyển app, Trung tâm điều khiển) chỉ che, quay lại là thấy ngay.
    @Test func inactiveOnlyCovers() async {
        let (lock, _, _) = makeLock()
        await lock.unlock()   // khởi động đã khoá: mở trước
        lock.sceneBecameInactive()
        #expect(lock.isCovered)
        #expect(!lock.isLocked)
        #expect(lock.hidesContent)
        lock.sceneBecameActive()
        #expect(!lock.hidesContent)
    }

    /// Vào nền rồi quay lại: vẫn khoá cho tới khi xác thực thành công.
    @Test func backgroundLocksUntilUnlocked() async {
        let (lock, fake, _) = makeLock()
        await lock.unlock()
        lock.sceneBecameInactive()
        lock.sceneEnteredBackground()
        lock.sceneBecameInactive()
        lock.sceneBecameActive()
        #expect(lock.isLocked)
        #expect(!lock.isCovered)
        #expect(lock.hidesContent)

        await lock.unlock()
        #expect(!lock.isLocked)
        #expect(!lock.hidesContent)
        #expect(await fake.attempts == 2)
    }

    /// Sai khuôn mặt hoặc bấm Huỷ: vẫn khoá và báo thử lại. Lần sau đúng thì mở.
    @Test func failedAttemptKeepsLocked() async {
        let (lock, _, _) = makeLock(enabled: true, [.failure, .success])
        await lock.unlock()
        #expect(lock.isLocked)
        #expect(lock.lastAttemptFailed)

        await lock.unlock()
        #expect(!lock.isLocked)
        #expect(!lock.lastAttemptFailed)
    }

    /// iPhone không còn mật mã: mở luôn, không để người dùng bị khoá ngoài app mãi.
    @Test func unavailableAuthenticationUnlocks() async {
        let (lock, _, _) = makeLock(enabled: true, [.unavailable])
        await lock.unlock()
        #expect(!lock.isLocked)
    }

    /// Đang mở thì bấm "Mở khoá" (nếu có) không hỏi Face ID.
    @Test func unlockWhenUnlockedDoesNotAuthenticate() async {
        let (lock, fake, _) = makeLock(enabled: false)
        await lock.unlock()
        #expect(await fake.attempts == 0)
    }

    /// Công tắc bị tắt trong lúc đang khoá: mở luôn, không hỏi Face ID cho chức năng đã tắt.
    @Test func disablingWhileLockedUnlocks() async {
        let (lock, fake, toggle) = makeLock()
        #expect(lock.isLocked)
        toggle.isOn = false
        lock.sceneBecameActive()
        #expect(!lock.isLocked)
        #expect(await fake.attempts == 0)
    }

    /// Bật công tắc: xác thực một lần, Cài đặt dựa vào kết quả để giữ hay tắt lại công tắc.
    @Test(arguments: [AuthenticationResult.success, .failure, .unavailable])
    func confirmEnablingReturnsResult(result: AuthenticationResult) async {
        let (lock, fake, _) = makeLock(enabled: false, [result])
        #expect(await lock.confirmEnabling() == result)
        #expect(await fake.attempts == 1)
        #expect(!lock.isAuthenticating)
        #expect(!lock.isLocked)   // xác nhận bật không làm khoá app ngay
    }
}

struct FakeAuthenticatorTests {
    /// Hết danh sách thì lặp lại kết quả cuối.
    @Test func repeatsLastResult() async {
        let fake = FakeAuthenticator(.matchOnce)
        #expect(await fake.authenticate(reason: "") == .success)
        #expect(await fake.authenticate(reason: "") == .failure)
        #expect(await fake.authenticate(reason: "") == .failure)
    }

    @Test func emptyResultsFail() async {
        #expect(await FakeAuthenticator(results: []).authenticate(reason: "") == .failure)
    }

    /// Giá trị của `-fake-biometrics` mà UI test truyền vào. Đổi tên là UI test chọn nhầm bản giả.
    @Test func modeNamesAreStable() {
        #expect(FakeBiometrics.allCases.map(\.rawValue) == ["match", "nomatch", "matchOnce"])
    }

    @Test func readsValueAfterFlag() {
        let flag = LaunchArgument.fakeBiometrics
        #expect(LaunchArgument.value(after: flag, in: ["-ui-testing", flag, "match", "-demo"]) == "match")
        #expect(LaunchArgument.value(after: flag, in: ["-ui-testing", flag]) == nil)
        #expect(LaunchArgument.value(after: flag, in: ["-ui-testing"]) == nil)
    }
}
