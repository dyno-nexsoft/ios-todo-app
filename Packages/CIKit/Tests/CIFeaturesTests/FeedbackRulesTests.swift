import Foundation
import Testing
@testable import CIFeatures
@testable import CIModels
@testable import CINetworking

// Haptics và mức hiệu ứng (Bài 19): logic thuần, chạy được cả trên Windows (`swift test`).
// Rung thật thì không test được: Simulator không có Taptic Engine, XCUITest cũng không đọc được rung.

struct HapticRulesTests {
    // MARK: - Job của mình kết thúc

    @Test(arguments: [JobState.queued, .running])
    func ownJobSucceededGivesSuccess(from old: JobState) {
        #expect(HapticRules.jobStateChanged(from: old, to: .succeeded, isOwnJob: true) == .success)
    }

    @Test(arguments: [JobState.queued, .running])
    func ownJobFailedGivesError(from old: JobState) {
        #expect(HapticRules.jobStateChanged(from: old, to: .failed, isOwnJob: true) == .error)
    }

    @Test func cancelledJobDoesNotVibrate() {
        // Người dùng tự bấm huỷ, đã có hộp thoại xác nhận
        #expect(HapticRules.jobStateChanged(from: .running, to: .cancelled, isOwnJob: true) == nil)
    }

    @Test func otherPeoplesJobDoesNotVibrate() {
        #expect(HapticRules.jobStateChanged(from: .running, to: .succeeded, isOwnJob: false) == nil)
        #expect(HapticRules.jobStateChanged(from: .running, to: .failed, isOwnJob: false) == nil)
    }

    @Test func unfinishedChangesDoNotVibrate() {
        #expect(HapticRules.jobStateChanged(from: .queued, to: .running, isOwnJob: true) == nil)
        #expect(HapticRules.jobStateChanged(from: .running, to: .unknown("paused"), isOwnJob: true) == nil)
        #expect(HapticRules.jobStateChanged(from: .running, to: .running, isOwnJob: true) == nil)
    }

    @Test func alreadyFinishedJobDoesNotVibrateAgain() {
        // Job đã xong từ trước (ví dụ thành công → bị máy chủ đánh dấu lỗi): không phải lúc "vừa xong"
        #expect(HapticRules.jobStateChanged(from: .succeeded, to: .failed, isOwnJob: true) == nil)
        #expect(HapticRules.jobStateChanged(from: .failed, to: .failed, isOwnJob: true) == nil)
    }

    // MARK: - Bộ lọc và kéo làm mới

    @Test func filterChangeGivesSelection() {
        #expect(HapticRules.filterChanged(from: nil, to: .failed) == .selection)
        #expect(HapticRules.filterChanged(from: .failed, to: .running) == .selection)
        #expect(HapticRules.filterChanged(from: .failed, to: nil) == .selection)
        #expect(HapticRules.filterChanged(from: .failed, to: .failed) == nil)
    }

    @Test func refreshGivesLightImpactOrError() {
        #expect(HapticRules.refreshFinished(failed: false) == .lightImpact)
        #expect(HapticRules.refreshFinished(failed: true) == .error)
    }
}

struct MotionLevelTests {
    @Test func normalUseHasFullMotion() {
        #expect(MotionLevel.resolve(reduceMotion: false, isUITesting: false, animationsInUITest: false) == .full)
        #expect(MotionLevel.full.allowsMovement)
    }

    @Test func reduceMotionKeepsOnlyFades() {
        let level = MotionLevel.resolve(reduceMotion: true, isUITesting: false, animationsInUITest: false)
        #expect(level == .fadeOnly)
        #expect(!level.allowsMovement)
    }

    @Test func uiTestsHaveNoNewAnimationsUnlessAsked() {
        #expect(MotionLevel.resolve(reduceMotion: false, isUITesting: true, animationsInUITest: false) == .off)
        #expect(MotionLevel.resolve(reduceMotion: true, isUITesting: true, animationsInUITest: false) == .off)
        // UI test xin bật hiệu ứng: vẫn tôn trọng Giảm chuyển động
        #expect(MotionLevel.resolve(reduceMotion: false, isUITesting: true, animationsInUITest: true) == .full)
        #expect(MotionLevel.resolve(reduceMotion: true, isUITesting: true, animationsInUITest: true) == .fadeOnly)
        #expect(!MotionLevel.off.allowsMovement)
    }
}

/// Kéo làm mới danh sách job: ViewModel tạo sự kiện rung mới sau mỗi lần xong.
@MainActor
struct RefreshHapticTests {
    @Test func eachRefreshMakesNewEvent() async {
        let model = JobsViewModel(api: DemoCIServer())
        #expect(model.refreshHaptic == nil)

        await model.refresh()
        #expect(model.refreshHaptic == HapticEvent(number: 1, haptic: .lightImpact))

        // Cùng kết quả nhưng là lần làm mới khác: sự kiện phải khác để SwiftUI rung lại
        await model.refresh()
        #expect(model.refreshHaptic == HapticEvent(number: 2, haptic: .lightImpact))
    }

    @Test func failedRefreshGivesError() async {
        let model = JobsViewModel(api: DemoCIServer(isOffline: true))
        await model.refresh()
        #expect(model.errorMessage != nil)
        #expect(model.refreshHaptic == HapticEvent(number: 1, haptic: .error))
    }

    @Test func automaticRefreshDoesNotVibrate() async {
        let model = JobsViewModel(api: DemoCIServer())
        await model.load()
        await model.refreshHead()
        #expect(model.refreshHaptic == nil)
    }
}
