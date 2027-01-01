import XCTest
import ComposableArchitecture
@testable import VoiLog

// Suspends until task cancellation by resuming the continuation via withTaskCancellationHandler.
// Used in NeverClock and play mocks to block without the UInt64 overflow issue of Task.sleep(nanoseconds: .max).
private func blockUntilCancelled() async throws {
    final class ContinuationBox: @unchecked Sendable {
        var value: CheckedContinuation<Void, Error>?
    }
    let box = ContinuationBox()
    try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            if Task.isCancelled {
                cont.resume(throwing: CancellationError())
            } else {
                box.value = cont
            }
        }
    } onCancel: {
        box.value?.resume(throwing: CancellationError())
    }
}

// A Clock whose sleep never resolves until the task is cancelled.
// This prevents clock.timer from firing ticks during playback tests.
private struct NeverClock: Clock {
    typealias Instant = ContinuousClock.Instant
    var now: ContinuousClock.Instant { ContinuousClock().now }
    var minimumResolution: Duration { .nanoseconds(1) }
    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        try await blockUntilCancelled()
    }
}

@MainActor
final class PlaybackFeatureTests: XCTestCase {

    func testListPreviewPrefersNoteAndNormalizesWhitespace() {
        var memo = makeMemo()
        memo.text = "  Meeting\n  notes  "
        memo.aiTranscriptionText = "Transcript"
        XCTAssertEqual(memo.listPreview, "Meeting notes")
        memo.text = " \n "
        XCTAssertEqual(memo.listPreview, "Transcript")
        memo.aiTranscriptionText = ""
        XCTAssertNil(memo.listPreview)
    }

    func testListPreviewBoundsLongText() {
        var memo = makeMemo()
        memo.text = String(repeating: "あ", count: 500)
        XCTAssertEqual(memo.listPreview?.count, 180)
    }

    private let testID = UUID()

    private func makeMemo(id: UUID? = nil) -> PlaybackFeature.VoiceMemo {
        PlaybackFeature.VoiceMemo(
            id: id ?? testID,
            title: "テスト録音",
            date: Date(),
            duration: 5.0,
            url: URL(fileURLWithPath: "/tmp/test.m4a")
        )
    }

    func testSavedRecordingSuggestionUsesSavedIDAndRespectsEligibility() async {
        var state = PlaybackFeature.State()
        state.hasPurchasedPremium = false
        state.adBasedTranscriptionUnlockCount = 0
        state.justSavedMemoID = testID
        state.voiceMemos = [makeMemo(id: UUID())]
        XCTAssertNil(state.transcriptionSuggestion)
        state.voiceMemos.append(makeMemo())
        XCTAssertEqual(state.transcriptionSuggestion?.id, testID)
        state.adBasedTranscriptionUnlockCount = UserDefaultsClient.freeAdBasedTranscriptionLimit
        XCTAssertNil(state.transcriptionSuggestion)
        state.hasPurchasedPremium = true
        XCTAssertEqual(state.transcriptionSuggestion?.id, testID)
        state.voiceMemos[1].aiTranscriptionText = "Done"
        XCTAssertNil(state.transcriptionSuggestion)
        state.voiceMemos[1].aiTranscriptionText = ""
        let store = TestStore(initialState: state) { PlaybackFeature() }
        await store.send(.view(.dismissTranscriptionSuggestion)) {
            $0.justSavedMemoID = nil
        }
        XCTAssertNil(store.state.transcriptionSuggestion)
    }

    private func mockRepository() -> VoiceMemoRepositoryClient {
        .init(
            insert: { _ in true },
            selectAllData: { [] },
            fetch: { _ in nil },
            delete: { _ in },
            update: { _ in },
            updateTitle: { _, _ in },
            updateTags: { _, _ in },
            updateMeetingMinutes: { _, _ in },
            syncToCloud: { true },
            checkForDifferences: { false },
            restoreOrphanedRecordings: { 0 }
        )
    }

    func testDetailDismissPreservesPlayback() async {
        var initial = PlaybackFeature.State()
        initial.voiceMemos = [makeMemo()]
        initial.currentPlayingMemo = testID
        initial.playbackState = .playing
        initial.currentTime = 2
        let store = TestStore(initialState: initial) { PlaybackFeature() }
        await store.send(.view(.showMemoDetails(testID))) {
            $0.selectedMemoForDetails = self.testID
            $0.showDetailSheet = true
        }
        await store.send(.view(.hideDetailSheet)) {
            $0.selectedMemoForDetails = nil
            $0.showDetailSheet = false
        }
    }

    func testPauseSeekAndSpeedPreserveSession() async {
        var initial = PlaybackFeature.State()
        initial.voiceMemos = [makeMemo()]
        initial.currentPlayingMemo = testID
        initial.playbackState = .playing
        initial.currentTime = 2
        let pauses = LockIsolated(0)
        let seeks = LockIsolated<[Double]>([])
        let speeds = LockIsolated<[AudioPlayerClient.PlaybackSpeed]>([])
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            $0.audioPlayer.pause = { pauses.withValue { $0 += 1 } }
            $0.audioPlayer.seek = { value in seeks.withValue { $0.append(value) } }
            $0.audioPlayer.setSpeed = { value in speeds.withValue { $0.append(value) } }
        }
        await store.send(.view(.playPauseButtonTapped(testID))) { $0.playbackState = .paused }
        await store.send(.view(.seekTo(100))) { $0.currentTime = 5 }
        await store.send(.view(.seekTo(-10))) { $0.currentTime = 0 }
        await store.send(.view(.setPlaySpeed(.fast))) { $0.playSpeed = .fast }
        await store.finish()
        XCTAssertEqual(pauses.value, 1)
        XCTAssertEqual(seeks.value, [5, 0])
        XCTAssertEqual(speeds.value, [.fast])
        XCTAssertEqual(store.state.currentPlayingMemo, testID)
        XCTAssertEqual(store.state.playbackState, .paused)
    }

    // MARK: - toggleRepeatOne: false → true

    func testToggleRepeatOne_falseBecomesTrue() async {
        await withMainSerialExecutor {
            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.toggleRepeatOne)) {
                $0.isRepeatOne = true
            }
        }
    }

    // MARK: - toggleRepeatOne: true → false（独立ストアで検証）

    func testToggleRepeatOne_trueBecomeFalse() async {
        await withMainSerialExecutor {
            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }
            store.exhaustivity = .off

            // 1回目: false → true
            await store.send(.view(.toggleRepeatOne)) {
                $0.isRepeatOne = true
            }
            // 2回目: true → false（リグレッション: isRepeatOne がトグルできる）
            await store.send(.view(.toggleRepeatOne)) {
                $0.isRepeatOne = false
            }
        }
    }

    // MARK: - audioPlayerDidFinish: isRepeatOne off

    func testAudioPlayerDidFinish_repeatOneOff_sendsPlaybackFinished() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.isRepeatOne = false
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .playing

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.audioPlayerDidFinish)
            await store.receive(\.playbackFinished, timeout: .seconds(5)) {
                $0.playbackState = .idle
                $0.currentPlayingMemo = nil
                $0.currentTime = 0
            }
        }
    }

    // MARK: - audioPlayerDidFinish: isRepeatOne on, no memo

    func testAudioPlayerDidFinish_repeatOneOn_noCurrentMemo_fallsThrough() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.isRepeatOne = true
            // currentPlayingMemo = nil のままなのでメモが見つからず playbackFinished に落ちる

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.audioPlayerDidFinish)
            await store.receive(\.playbackFinished)
        }
    }

    // MARK: - audioPlayerDidFinish: isRepeatOne on, restartsPlayback

    /// isRepeatOne ON 時に audioPlayerDidFinish → playbackFinished でなく
    /// 先頭から再生が再開されることを確認（playbackFinished → state リセットが起きない）
    func testAudioPlayerDidFinish_repeatOneOn_restartsAtBeginning() async {
        var initial = PlaybackFeature.State()
        initial.isRepeatOne = true
        initial.voiceMemos = [makeMemo()]
        initial.currentPlayingMemo = testID
        initial.playbackState = .playing

        let playStartTimes = LockIsolated<[TimeInterval]>([])
        let (playSignal, playSignalCont) = AsyncStream<TimeInterval>.makeStream()

        let store = TestStore(initialState: initial) {
            PlaybackFeature()
        } withDependencies: {
            $0.voiceMemoRepository = mockRepository()
            $0.continuousClock = NeverClock()
            $0.audioPlayer = AudioPlayerClient(
                play: { _, startTime, _, _, _ in
                    playStartTimes.withValue { $0.append(startTime) }
                    playSignalCont.yield(startTime)
                    // Blocks until task cancellation; throws CancellationError so
                    // startPlayback's catch block runs instead of re-sending audioPlayerDidFinish
                    try await blockUntilCancelled()
                    return true
                },
                stop: { true },
                getCurrentTime: { 0 }
            )
            $0.nowPlayingClient = NowPlayingClient(update: { _ in })
        }
        store.exhaustivity = .off

        await store.send(.audioPlayerDidFinish)

        // play(startTime: 0) が呼ばれるまで待機
        let firstStartTime = await playSignal.first(where: { _ in true })
        XCTAssertEqual(firstStartTime, 0, "repeat.1 ON: 先頭 (startTime=0) から再生")
        XCTAssertEqual(playStartTimes.value.count, 1, "play が1回だけ呼ばれる")
        // playbackFinished は送られていないのでリセットされない
        XCTAssertEqual(store.state.currentPlayingMemo, testID)
        XCTAssertTrue(store.state.isRepeatOne)

        // Cancel the running effect before test ends to prevent task leak
        await store.send(.view(.stopButtonTapped))
    }

    // MARK: - geminiTranscriptionSaved: state更新 + リポジトリ永続化

    func testGeminiTranscriptionSaved_updatesStateAndPersists() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.selectedMemoForTranscription = testID
            initial.showTranscriptionSheet = true

            let updatedVoices = LockIsolated<[VoiceMemoRepositoryClient.VoiceMemoVoice]>([])

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = VoiceMemoRepositoryClient(
                    insert: { _ in true },
                    selectAllData: { [] },
                    fetch: { _ in nil },
                    delete: { _ in },
                    update: { voice in updatedVoices.withValue { $0.append(voice) } },
                    updateTitle: { _, _ in },
                    updateTags: { _, _ in },
                    updateMeetingMinutes: { _, _ in },
                    syncToCloud: { true },
                    checkForDifferences: { false },
                    restoreOrphanedRecordings: { 0 }
                )
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }

            await store.send(.view(.geminiTranscriptionSaved(testID, "文字起こしテキスト"))) {
                $0.showTranscriptionSheet = false
                $0.selectedMemoForTranscription = nil
                $0.voiceMemos[0].aiTranscriptionText = "文字起こしテキスト"
            }
            await store.finish()

            // Core Data への永続化が呼ばれたことを確認
            XCTAssertEqual(updatedVoices.value.count, 1, "voiceMemoRepository.update が1回呼ばれるべき")
            XCTAssertEqual(updatedVoices.value.first?.aiTranscriptionText, "文字起こしテキスト")
            XCTAssertEqual(updatedVoices.value.first?.uuid, testID)
        }
    }

    // MARK: - showTranscription: sheet表示状態の設定

    func testShowTranscription_setsSheetState() async {
        await withMainSerialExecutor {
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = true

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { _, _ in XCTFail("premium user should not see ad") }
                )
            }

            await store.send(.view(.showTranscription(testID))) {
                $0.selectedMemoForTranscription = self.testID
                $0.showTranscriptionSheet = true
            }
        }
    }

    // MARK: - hideTranscription: sheet非表示状態のリセット

    func testHideTranscription_clearsSheetState() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.selectedMemoForTranscription = testID
            initial.showTranscriptionSheet = true

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }

            await store.send(.view(.hideTranscription)) {
                $0.showTranscriptionSheet = false
                $0.selectedMemoForTranscription = nil
            }
        }
    }

    // MARK: - geminiTranscriptionSaved: 存在しないmemoIDは無視

    func testGeminiTranscriptionSaved_unknownID_doesNothing() async {
        await withMainSerialExecutor {
            let unknownID = UUID()
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]  // testID のメモのみ
            initial.showTranscriptionSheet = true
            initial.selectedMemoForTranscription = unknownID

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }

            // unknownID は voiceMemos に存在しないので状態変化はsheetのクリアのみ
            await store.send(.view(.geminiTranscriptionSaved(unknownID, "テキスト"))) {
                $0.showTranscriptionSheet = false
                $0.selectedMemoForTranscription = nil
            }
            // メモのテキストは変化しない
            XCTAssertEqual(store.state.voiceMemos[0].text, "")
        }
    }

    // MARK: - リワード広告 / 文字起こし premium gate

    func testShowTranscription_premiumUser_opensSheetDirectly() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = true
            initialState.voiceMemos = [
                PlaybackFeature.VoiceMemo(
                    id: memoID, title: "test", date: .now, duration: 10,
                    url: URL(fileURLWithPath: "/tmp/test.m4a")
                )
            ]
            initialState.selectedMemoForTranscription = memoID

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { _, _ in XCTFail("premium user should not see ad") }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.showTranscription(memoID))) {
                $0.showTranscriptionSheet = true
            }
        }
    }

    func testShowTranscription_freeUser_adWatched_opensSheet() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var rewardedCalled = false
            let persistedUnlockCounts = LockIsolated<[Int]>([])
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = 0
            initialState.selectedMemoForTranscription = memoID

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.userDefaults.setAdBasedTranscriptionUnlockCount = { count in
                    persistedUnlockCounts.withValue { $0.append(count) }
                }
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { onRewarded, _ in
                        rewardedCalled = true
                        onRewarded()
                    }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.showTranscription(memoID))) {
                $0.showRewardedAdConfirmation = true
            }
            XCTAssertFalse(rewardedCalled, "広告は視聴に同意するまで表示しない")
            await store.send(.view(.confirmRewardedAd)) {
                $0.showRewardedAdConfirmation = false
                $0.isRewardedAdInFlight = true
            }
            await store.receive(\.view.rewardedAdCompleted) {
                $0.isRewardedAdInFlight = false
                $0.adBasedTranscriptionUnlockCount = 1
                $0.showTranscriptionSheet = true
            }
            XCTAssertTrue(rewardedCalled)
            XCTAssertEqual(persistedUnlockCounts.value, [1])
        }
    }

    func testShowTranscription_freeUser_adSkipped_showsPremiumPrompt() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { _, onSkipped in onSkipped() }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.showTranscription(memoID))) {
                $0.selectedMemoForTranscription = memoID
                $0.showRewardedAdConfirmation = true
            }
            await store.send(.view(.confirmRewardedAd)) {
                $0.showRewardedAdConfirmation = false
                $0.isRewardedAdInFlight = true
            }
            await store.receive(\.view.rewardedAdSkipped) {
                $0.isRewardedAdInFlight = false
                $0.selectedMemoForTranscription = nil
                $0.transcriptionPromptReason = .adSkipped
                $0.showTranscriptionPremiumPrompt = true
            }
        }
    }

    // MARK: - 無料アンロック上限（issue #207: 広告視聴バイパスに上限がなく無料で使い放題だった不具合の修正）

    func testShowTranscription_freeUser_belowLimit_watchesAdAndIncrementsUnlockCount() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = 1
            var rewardedCalled = false
            var persistedCount: Int?

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { onRewarded, _ in
                        rewardedCalled = true
                        onRewarded()
                    }
                )
                $0.userDefaults.setAdBasedTranscriptionUnlockCount = { persistedCount = $0 }
            }
            store.exhaustivity = .off

            XCTAssertEqual(store.state.adBasedTranscriptionUnlockCount, 1)
            XCTAssertTrue(store.state.hasFreeTranscriptionUnlockRemaining)

            await store.send(.view(.showTranscription(memoID))) {
                $0.selectedMemoForTranscription = memoID
                $0.showRewardedAdConfirmation = true
            }
            XCTAssertFalse(rewardedCalled)
            await store.send(.view(.confirmRewardedAd)) {
                $0.showRewardedAdConfirmation = false
                $0.isRewardedAdInFlight = true
            }
            await store.receive(\.view.rewardedAdCompleted) {
                $0.isRewardedAdInFlight = false
                $0.adBasedTranscriptionUnlockCount = 2
                $0.showTranscriptionSheet = true
            }
            XCTAssertTrue(rewardedCalled)
            XCTAssertEqual(persistedCount, 2)
        }
    }

    func testShowTranscription_freeUser_atLimit_skipsAdAndShowsFreeLimitReachedPrompt() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = UserDefaultsClient.freeAdBasedTranscriptionLimit

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { _, _ in XCTFail("free-limit到達後は広告を出さずpremium promptへ直行するべき") }
                )
            }
            store.exhaustivity = .off

            XCTAssertFalse(store.state.hasFreeTranscriptionUnlockRemaining)

            await store.send(.view(.showTranscription(memoID))) {
                $0.selectedMemoForTranscription = nil
                $0.transcriptionPromptReason = .freeLimitReached
                $0.showTranscriptionPremiumPrompt = true
            }
        }
    }

    func testRewardedAdConfirmation_cancelDoesNotShowAdOrConsumeUnlock() async {
        var initial = PlaybackFeature.State()
        initial.adBasedTranscriptionUnlockCount = 1
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.rewardedAdClient.show = { _, _ in XCTFail("Cancel must not show an ad") }
            $0.userDefaults.setAdBasedTranscriptionUnlockCount = { _ in
                XCTFail("Cancel must not consume a free use")
            }
        }

        await store.send(.view(.showTranscription(testID))) {
            $0.selectedMemoForTranscription = self.testID
            $0.showRewardedAdConfirmation = true
        }
        await store.send(.view(.cancelRewardedAd)) {
            $0.selectedMemoForTranscription = nil
            $0.showRewardedAdConfirmation = false
        }
        await store.send(.view(.confirmRewardedAd))
        await store.send(.view(.rewardedAdCompleted))
        XCTAssertEqual(store.state.adBasedTranscriptionUnlockCount, 1)
        await store.finish()
    }

    func testRewardedAd_duplicateConfirmationAndCallbacksOnlyUnlockOnce() async {
        var initial = PlaybackFeature.State()
        initial.adBasedTranscriptionUnlockCount = 0
        let adShows = LockIsolated(0)
        let persistedCounts = LockIsolated<[Int]>([])
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            // Leave completion under test control so duplicate taps occur during the ad.
            $0.rewardedAdClient.show = { _, _ in adShows.withValue { $0 += 1 } }
            $0.userDefaults.setAdBasedTranscriptionUnlockCount = { count in
                persistedCounts.withValue { $0.append(count) }
            }
        }

        await store.send(.view(.showTranscription(testID))) {
            $0.selectedMemoForTranscription = self.testID
            $0.showRewardedAdConfirmation = true
        }
        await store.send(.view(.confirmRewardedAd)) {
            $0.showRewardedAdConfirmation = false
            $0.isRewardedAdInFlight = true
        }
        await store.finish()
        await store.send(.view(.confirmRewardedAd))
        await store.send(.view(.showTranscription(UUID())))
        await store.send(.view(.rewardedAdCompleted)) {
            $0.isRewardedAdInFlight = false
            $0.adBasedTranscriptionUnlockCount = 1
            $0.showTranscriptionSheet = true
        }
        await store.send(.view(.rewardedAdCompleted))
        await store.send(.view(.rewardedAdSkipped))
        XCTAssertEqual(adShows.value, 1)
        XCTAssertEqual(persistedCounts.value, [1])
        XCTAssertEqual(store.state.selectedMemoForTranscription, testID)
    }

    func testRewardedAdConfirmation_rechecksPremiumBeforeShowingAd() async {
        var initial = PlaybackFeature.State()
        initial.hasPurchasedPremium = true
        initial.selectedMemoForTranscription = testID
        initial.showRewardedAdConfirmation = true
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.rewardedAdClient.show = { _, _ in XCTFail("Premium users must not see an ad") }
        }

        await store.send(.view(.confirmRewardedAd)) {
            $0.showRewardedAdConfirmation = false
            $0.showTranscriptionSheet = true
        }
    }

    func testRewardedAdConfirmation_rechecksFreeLimitBeforeShowingAd() async {
        var initial = PlaybackFeature.State()
        initial.adBasedTranscriptionUnlockCount = UserDefaultsClient.freeAdBasedTranscriptionLimit
        initial.selectedMemoForTranscription = testID
        initial.showRewardedAdConfirmation = true
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.rewardedAdClient.show = { _, _ in XCTFail("Exhausted free uses must not show an ad") }
        }

        await store.send(.view(.confirmRewardedAd)) {
            $0.showRewardedAdConfirmation = false
            $0.selectedMemoForTranscription = nil
            $0.transcriptionPromptReason = .freeLimitReached
            $0.showTranscriptionPremiumPrompt = true
        }
    }

    func testShowGeminiTranscriptionFromDetail_freeUserRequiresAdConsent() async {
        var initial = PlaybackFeature.State()
        initial.adBasedTranscriptionUnlockCount = 0
        initial.selectedMemoForDetails = testID
        initial.showDetailSheet = true
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.rewardedAdClient.show = { _, _ in XCTFail("Opening the confirmation must not show an ad") }
        }

        await store.send(.view(.showGeminiTranscriptionFromDetail(testID))) {
            $0.selectedMemoForDetails = nil
            $0.showDetailSheet = false
            $0.selectedMemoForTranscription = self.testID
            $0.showRewardedAdConfirmation = true
        }
    }

    func testShowGeminiTranscriptionFromDetail_freeUser_atLimit_skipsAdAndShowsFreeLimitReachedPrompt() async {
        await withMainSerialExecutor {
            let memoID = UUID()
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = UserDefaultsClient.freeAdBasedTranscriptionLimit
            initialState.selectedMemoForDetails = memoID
            initialState.showDetailSheet = true

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { },
                    show: { _, _ in XCTFail("free-limit到達後は広告を出さずpremium promptへ直行するべき") }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.showGeminiTranscriptionFromDetail(memoID))) {
                $0.showDetailSheet = false
                $0.selectedMemoForDetails = nil
                $0.transcriptionPromptReason = .freeLimitReached
                $0.showTranscriptionPremiumPrompt = true
            }
        }
    }

    func testUpgradeFromTranscriptionPrompt_dismissesAndShowsPaywall() async {
        await withMainSerialExecutor {
            var initialState = PlaybackFeature.State()
            initialState.showTranscriptionPremiumPrompt = true

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true }, stop: { true }, getCurrentTime: { 0 }
                )
                $0.rewardedAdClient = .testValue
            }
            store.exhaustivity = .off

            await store.send(.view(.upgradeFromTranscriptionPrompt)) {
                $0.showTranscriptionPremiumPrompt = false
            }
            // delegate(.showTranscriptionPaywall) はここで dispatch されるが Action が Equatable 非準拠のため
            // exhaustivity = .off で skip（VoiceAppFeature 側でペイウォール制御をテスト済み）
        }
    }

    // MARK: - volumeBoostChanged: state更新 + UserDefaults永続化

    func testVolumeBoostChanged_updatesStateAndPersists() async {
        await withMainSerialExecutor {
            var persistedBoost: Float?

            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
                $0.userDefaults.setPlaybackVolumeBoost = { persistedBoost = $0 }
            }
            store.exhaustivity = .off

            await store.send(.view(.volumeBoostChanged(2.0))) {
                $0.volumeBoost = 2.0
            }

            XCTAssertEqual(persistedBoost, 2.0)
        }
    }

    // MARK: - volumeBoostApplied: 再生中ならstartPlaybackを呼ぶ

    func testVolumeBoostApplied_whenNotPlaying_doesNothing() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.playbackState = .idle

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in
                        XCTFail("play should not be called when not playing")
                        return true
                    },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }

            await store.send(.view(.volumeBoostApplied))
        }
    }

    // MARK: - nowPlayingCommand: ロック画面/コントロールセンターからの操作（issue #190）

    func testNowPlayingCommand_pause_whilePlaying_pausesAndUpdatesNowPlaying() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .playing
            initial.currentTime = 3.5

            let pauseCalled = LockIsolated(false)
            let publishedInfo = LockIsolated<[NowPlayingInfo?]>([])

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: { pauseCalled.setValue(true) },
                    resume: {}
                )
                $0.nowPlayingClient = NowPlayingClient(update: { info in
                    publishedInfo.withValue { $0.append(info) }
                })
            }

            await store.send(.nowPlayingCommand(.pause)) {
                $0.playbackState = .paused
            }

            XCTAssertTrue(pauseCalled.value)
            XCTAssertEqual(publishedInfo.value.last??.isPlaying, false)
            XCTAssertEqual(publishedInfo.value.last??.elapsedTime, 3.5)
        }
    }

    func testNowPlayingCommand_pause_whileIdle_doesNothing() async {
        await withMainSerialExecutor {
            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: { XCTFail("再生していない時にpauseが呼ばれてはいけない") },
                    resume: {}
                )
            }

            await store.send(.nowPlayingCommand(.pause))
        }
    }

    func testNowPlayingCommand_play_whilePaused_resumesFromSamePosition() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .paused
            initial.currentTime = 3.5

            let resumeCalled = LockIsolated(false)

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in
                        XCTFail("resumeはplayを呼び直さず、同じインスタンスをresumeするはず")
                        return true
                    },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: {},
                    resume: { resumeCalled.setValue(true) }
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.nowPlayingCommand(.play)) {
                $0.playbackState = .playing
            }

            XCTAssertTrue(resumeCalled.value)
            XCTAssertEqual(store.state.currentTime, 3.5, "位置がリセットされず再開されるはず")
        }
    }

    func testNowPlayingCommand_play_whileIdle_doesNothing() async {
        await withMainSerialExecutor {
            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: {},
                    resume: { XCTFail("再生していない時にresumeが呼ばれてはいけない") }
                )
            }

            await store.send(.nowPlayingCommand(.play))
        }
    }

    func testNowPlayingCommand_togglePlayPause_whilePlaying_sendsPause() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .playing

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: {},
                    resume: {}
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.nowPlayingCommand(.togglePlayPause))
            await store.receive(\.nowPlayingCommand) {
                $0.playbackState = .paused
            }
        }
    }

    func testNowPlayingCommand_togglePlayPause_whilePaused_sendsPlay() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .paused

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: {},
                    resume: {}
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.nowPlayingCommand(.togglePlayPause))
            await store.receive(\.nowPlayingCommand) {
                $0.playbackState = .playing
            }
        }
    }

    func testNowPlayingCommand_seek_whileNothingPlaying_doesNothing() async {
        await withMainSerialExecutor {
            let store = TestStore(initialState: PlaybackFeature.State()) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in
                        XCTFail("再生していない時にplayが呼ばれてはいけない")
                        return true
                    },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
            }

            await store.send(.nowPlayingCommand(.seek(10)))
        }
    }

    func testPlayPauseButtonTapped_whilePaused_resumesInsteadOfRestarting() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .paused
            initial.currentTime = 2.0

            let resumeCalled = LockIsolated(false)

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in
                        XCTFail("一時停止からの再開はplayを呼び直してはいけない")
                        return true
                    },
                    stop: { true },
                    getCurrentTime: { 0 },
                    pause: {},
                    resume: { resumeCalled.setValue(true) }
                )
                $0.nowPlayingClient = NowPlayingClient(update: { _ in })
            }

            await store.send(.view(.playPauseButtonTapped(testID))) {
                $0.playbackState = .playing
            }

            XCTAssertTrue(resumeCalled.value)
            XCTAssertEqual(store.state.currentTime, 2.0, "位置がリセットされないはず")
        }
    }

    func testStopButtonTapped_clearsNowPlayingInfo() async {
        await withMainSerialExecutor {
            var initial = PlaybackFeature.State()
            initial.voiceMemos = [makeMemo()]
            initial.currentPlayingMemo = testID
            initial.playbackState = .playing

            let clearedCount = LockIsolated(0)

            let store = TestStore(initialState: initial) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.audioPlayer = AudioPlayerClient(
                    play: { _, _, _, _, _ in true },
                    stop: { true },
                    getCurrentTime: { 0 }
                )
                $0.nowPlayingClient = NowPlayingClient(update: { info in
                    if info == nil { clearedCount.withValue { $0 += 1 } }
                })
            }

            await store.send(.view(.stopButtonTapped)) {
                $0.playbackState = .idle
                $0.currentPlayingMemo = nil
                $0.currentTime = 0
            }

            XCTAssertEqual(clearedCount.value, 1)
        }
    }

    // MARK: - リワード広告のプリロード条件（広告歩留まり調査 2026-09）

    func testOnAppear_freeUserWithUnlocksRemaining_preloadsRewardedAd() async {
        await withMainSerialExecutor {
            let preloadCalled = LockIsolated(false)
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = 0

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { preloadCalled.setValue(true) },
                    show: { _, onSkipped in onSkipped() }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.onAppear))
            await store.finish()

            XCTAssertTrue(preloadCalled.value, "無料枠が残っている間はプリロードすること")
        }
    }

    func testOnAppear_freeUserAtLimit_doesNotPreloadRewardedAd() async {
        await withMainSerialExecutor {
            let preloadCalled = LockIsolated(false)
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = false
            initialState.adBasedTranscriptionUnlockCount = UserDefaultsClient.freeAdBasedTranscriptionLimit

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { preloadCalled.setValue(true) },
                    show: { _, onSkipped in onSkipped() }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.onAppear))
            await store.finish()

            // 上限到達後は show() が呼ばれる経路が無いため、リクエストしても表示されない。
            // 表示率が3.1%まで落ちていた主因なので、リクエスト自体を止める。
            XCTAssertFalse(preloadCalled.value, "無料枠を使い切ったらプリロードしないこと")
        }
    }

    func testOnAppear_premiumUser_doesNotPreloadRewardedAd() async {
        await withMainSerialExecutor {
            let preloadCalled = LockIsolated(false)
            var initialState = PlaybackFeature.State()
            initialState.hasPurchasedPremium = true

            let store = TestStore(initialState: initialState) {
                PlaybackFeature()
            } withDependencies: {
                $0.voiceMemoRepository = mockRepository()
                $0.rewardedAdClient = RewardedAdClient(
                    preload: { preloadCalled.setValue(true) },
                    show: { _, onSkipped in onSkipped() }
                )
            }
            store.exhaustivity = .off

            await store.send(.view(.onAppear))
            await store.finish()

            XCTAssertFalse(preloadCalled.value, "プレミアム会員にはリクエストも投げないこと")
        }
    }
}
