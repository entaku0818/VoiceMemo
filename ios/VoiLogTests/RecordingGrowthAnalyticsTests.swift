import XCTest
import ComposableArchitecture
@testable import VoiLog

@MainActor
final class RecordingGrowthAnalyticsTests: XCTestCase {
    struct Event: Equatable { var name: String; var values: [String: String] }
    private let events = LockIsolated<[Event]>([])
    private func spy() -> FirebaseAnalyticsClient {
        let events = events
        return .init(logEvent: { name, values in
            let strings = (values ?? [:]).compactMapValues { $0 as? String }
            XCTAssertEqual(strings.count, values?.count ?? 0)
            events.withValue { $0.append(Event(name: name, values: strings)) }
        }, setUserProperty: { _, _ in XCTFail("No properties") }, setUserId: { _ in XCTFail("No IDs") })
    }
    private func memo() -> PlaybackFeature.VoiceMemo {
        .init(title: "PRIVATE RECORDING NAME", date: Date(), duration: 30,
              url: URL(fileURLWithPath: "/tmp/private.wav"), text: "PRIVATE SEARCH CONTENT", tags: [RecordingScene.voicePractice.rawValue])
    }

    func testTypingAndRepeatedSubmitDoNotEmitPerKeyEvents() async {
        var initial = PlaybackFeature.State(); initial.voiceMemos = [memo()]
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await store.send(.binding(.set(\.searchQuery, "PRIVATE"))) { $0.searchQuery = "PRIVATE" }
        await store.send(.binding(.set(\.searchQuery, "PRIVATE SEARCH"))) { $0.searchQuery = "PRIVATE SEARCH" }
        XCTAssertTrue(events.value.isEmpty)
        await store.send(.view(.searchSubmitted)) { $0.lastSubmittedSearch = "PRIVATE SEARCH" }
        await store.send(.view(.searchSubmitted))
        XCTAssertEqual(events.value, [.init(name: "recording_search_executed", values: ["schema_version": "1", "result_bucket": "one"])])
        await store.send(.binding(.set(\.searchQuery, "no match"))) { $0.searchQuery = "no match"; $0.lastSubmittedSearch = nil }
        await store.send(.view(.searchSubmitted)) { $0.lastSubmittedSearch = "no match" }
        XCTAssertEqual(events.value.last?.values["result_bucket"], "none")
        XCTAssertFalse(events.value.description.contains("PRIVATE"))
    }

    func testOpeningUnsubmittedResultEmitsExecutionBeforeOpenWithoutContent() async {
        let voice = memo()
        var initial = PlaybackFeature.State(); initial.voiceMemos = [voice]; initial.searchQuery = "PRIVATE SEARCH"
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await store.send(.view(.searchResultOpened(voice.id, .transcript))) { $0.lastSubmittedSearch = "PRIVATE SEARCH" }
        XCTAssertEqual(events.value.map(\.name), ["recording_search_executed", "recording_search_result_opened"])
        XCTAssertEqual(events.value.last?.values["source"], "transcript")
        await store.send(.view(.searchResultOpened(UUID(), .transcript)))
        XCTAssertEqual(events.value.count, 2)
        XCTAssertFalse(events.value.description.contains(voice.id.uuidString))
    }

    func testSceneAndFilterAreFixedAndNoOpSelectionsAreSuppressed() async {
        let voice = memo()
        var initial = PlaybackFeature.State(); initial.voiceMemos = [voice]
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.firebaseAnalytics = spy(); $0.voiceMemoRepository.updateTags = { _, _ in }
        }
        await store.send(.view(.setScene(voice.id, .voicePractice)))
        XCTAssertTrue(events.value.isEmpty)
        await store.send(.view(.setScene(voice.id, .meeting))) { $0.voiceMemos[0].tags = [RecordingScene.meeting.rawValue] }
        await store.finish()
        await store.send(.binding(.set(\.sceneFilter, "practice"))) { $0.sceneFilter = "practice"; $0.lastLoggedSceneFilter = "practice" }
        await store.send(.binding(.set(\.sceneFilter, "practice")))
        XCTAssertEqual(events.value.count, 2)
        XCTAssertEqual(events.value[0].values["scene"], "meeting")
        XCTAssertEqual(events.value[1].values["filter"], "practice")
        XCTAssertNil(RecordingGrowthEvent.Filter("FREE CUSTOM TAG"))
    }

    func testPracticeFailureReportsNoRawErrorAndDoesNotDuplicateRecordingEvents() async {
        let voice = memo()
        var initial = PlaybackFeature.State(); initial.voiceMemos = [voice]
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.firebaseAnalytics = spy(); $0.continuousClock = TestClock()
            $0.nowPlayingClient.update = { _ in }
            $0.audioPlayer.play = { _, _, _, _, _ in throw NSError(domain: "PRIVATE ERROR", code: 1) }
        }
        await store.send(.view(.playPauseButtonTapped(voice.id))) { $0.currentPlayingMemo = voice.id; $0.playbackState = .playing }
        await store.receive(\.playbackFinished) { $0.currentPlayingMemo = nil; $0.playbackState = .idle }
        await store.finish()
        XCTAssertEqual(events.value.map { $0.values["outcome"] }, ["requested", "failed"])
        XCTAssertEqual(Set(events.value.map(\.name)), ["practice_playback"])
        XCTAssertFalse(events.value.description.contains("PRIVATE"))
    }

    func testPracticeCompletionDoesNotCountPauseOrRedrawAsAStart() async {
        let voice = memo()
        var initial = PlaybackFeature.State(); initial.voiceMemos = [voice]
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
            $0.firebaseAnalytics = spy(); $0.continuousClock = TestClock()
            $0.nowPlayingClient.update = { _ in }
            $0.audioPlayer.play = { _, _, _, _, _ in true }
        }
        await store.send(.view(.playPauseButtonTapped(voice.id))) { $0.currentPlayingMemo = voice.id; $0.playbackState = .playing }
        await store.receive(\.audioPlayerDidFinish)
        await store.receive(\.playbackFinished) { $0.currentPlayingMemo = nil; $0.playbackState = .idle }
        await store.finish()
        XCTAssertEqual(events.value.map { $0.values["outcome"] }, ["requested", "completed"])
        var playing = PlaybackFeature.State(); playing.voiceMemos = [voice]; playing.currentPlayingMemo = voice.id; playing.playbackState = .playing
        let paused = TestStore(initialState: playing) { PlaybackFeature() } withDependencies: {
            $0.firebaseAnalytics = spy(); $0.nowPlayingClient.update = { _ in }; $0.audioPlayer.pause = {}
        }
        await paused.send(.view(.playPauseButtonTapped(voice.id))) { $0.playbackState = .paused }
        await paused.finish()
        XCTAssertEqual(events.value.count, 2)
    }

    func testSpeakerFilterAndShareCompletionAreActionBasedAndDeduplicated() async {
        let result = TranscriptionFeature.State.Result(transcription: "PRIVATE", segments: [.init(time: "0:01", speaker: "PRIVATE NAME", text: "PRIVATE BODY")], summary: "PRIVATE SUMMARY")
        let store = TestStore(initialState: SpeakerReviewFeature.State(result: result)) { SpeakerReviewFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await store.send(.speakerSelected("PRIVATE NAME")) { $0.selectedSpeaker = "PRIVATE NAME" }
        await store.send(.speakerSelected("PRIVATE NAME"))
        await store.send(.shareStarted) { $0.isSharing = true; $0.shareCompletionPending = true }
        await store.send(.shareStarted)
        await store.send(.sharePresentationDismissed) { $0.isSharing = false }
        XCTAssertEqual(events.value.count, 2, "Dismissal must not pretend the share completed")
        await store.send(.shareFinished(.completed)) { $0.shareCompletionPending = false }
        await store.send(.shareFinished(.completed))
        XCTAssertEqual(events.value.map(\.name), ["speaker_review_filtered", "speaker_share_started", "speaker_share_finished"])
        XCTAssertFalse(events.value.description.contains("PRIVATE"))
    }

    func testReminderSuccessFailuresAndCancelUseOnlyFixedValues() async throws {
        let analytics = spy(); let id = UUID()
        var client = ReviewReminderClient(schedule: { _, _ in }, scheduledDate: { _ in nil }, cancel: { _ in })
        try await client.scheduleTracked(id, .distantFuture, update: false, analytics: analytics)
        for failure: Error in [ReviewReminderClient.Failure.permissionDenied, ReviewReminderClient.Failure.pastDate, NSError(domain: "PRIVATE ERROR", code: 123)] {
            client.schedule = { _, _ in throw failure }
            do { try await client.scheduleTracked(id, .distantFuture, update: true, analytics: analytics); XCTFail("Expected error") } catch { }
        }
        client.cancelTracked(id, analytics: analytics)
        XCTAssertEqual(events.value.map { $0.values["outcome"] }, ["success", "permission_denied", "invalid_date", "system_failure", "requested"])
        XCTAssertFalse(events.value.description.contains(id.uuidString))
        XCTAssertFalse(events.value.description.contains("PRIVATE"))
    }

    func testReminderOpenOutcomesOnlyOncePerPendingRoute() async {
        let voice = memo()
        var initial = PlaybackFeature.State(); initial.pendingReviewMemoID = voice.id
        let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await store.send(.memosLoaded([])) { $0.pendingReviewMemoID = nil; $0.reviewTargetMissing = true }
        await store.send(.memosLoaded([]))
        XCTAssertEqual(events.value.map { $0.values["outcome"] }, ["missing"])
        var pending = PlaybackFeature.State(); pending.pendingReviewMemoID = voice.id
        let found = TestStore(initialState: pending) { PlaybackFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await found.send(.memosLoaded([voice])) {
            $0.pendingReviewMemoID = nil; $0.voiceMemos = [voice]; $0.selectedMemoForDetails = voice.id; $0.showDetailSheet = true
        }
        XCTAssertEqual(events.value.last?.values["outcome"], "success")
        var root = VoiceAppFeature.State(); root.recordingFeature.recordingState = .recording
        let app = TestStore(initialState: root) { VoiceAppFeature() } withDependencies: { $0.firebaseAnalytics = spy() }
        await app.send(.view(.openReviewReminder(voice.id))) { $0.queuedReviewMemoID = voice.id; $0.showRecordingLockAlert = true }
        await app.send(.view(.openReviewReminder(voice.id)))
        XCTAssertEqual(events.value.last?.values["outcome"], "deferred")
        XCTAssertEqual(events.value.count, 3)
    }

    func testBucketsAndPayloadVocabulary() {
        XCTAssertEqual([0, 1, 2, 5, 6, 10000].map { RecordingGrowthEvent.Bucket(count: $0).rawValue }, ["none", "one", "few", "few", "many", "many"])
        let samples: [RecordingGrowthEvent] = [.sceneSet(.unset), .sceneFilter(.all), .searchExecuted(.many), .searchOpened(.minutes), .practicePlayback(.presentation, .completed), .speakerFilter(.unassigned), .speakerShareStarted(.identified), .speakerShareFinished(.failed), .reminderScheduled(update: true, .systemFailure), .reminderCancelled, .reminderOpened(.success)]
        let allowed = Set(["schema_version", "scene", "outcome", "filter", "result_bucket", "source", "selection", "operation"])
        for event in samples {
            XCTAssertLessThanOrEqual(event.name.count, 40)
            XCTAssertTrue(Set(event.parameters.keys).isSubset(of: allowed))
        }
    }
}
