import XCTest
import ComposableArchitecture
@testable import VoiLog

@MainActor
final class RecordingGrowthTests: XCTestCase {
  private let id = UUID(uuidString: "00000000-0000-0000-0000-000000000123")!
  private func memo() -> PlaybackFeature.VoiceMemo {
    .init(id: id, title: "練習", date: Date(timeIntervalSince1970: 0), duration: 30,
          url: URL(fileURLWithPath: "/tmp/practice.wav"), text: "保存された本文", aiMeetingMinutesText: "納期は金曜日")
  }

  func testSearchFindsSavedMinutesAndStructuredAIWithoutGeneration() {
    var voice = memo()
    voice.aiTranscriptionText = TranscriptionFeature.State.Result(
      transcription: "今日は予算について", segments: [.init(time: "00:01", speaker: "A", text: "予算を確認")], summary: "予算会議"
    ).savedRepresentation
    XCTAssertEqual(voice.searchHits(for: "金曜日").map(\.source), [.minutes])
    XCTAssertEqual(voice.searchHits(for: "予算").map(\.source), [.aiTranscript])
    XCTAssertFalse(voice.searchHits(for: "予算")[0].content.contains("voilog-transcript-v1"))
    XCTAssertEqual(voice.searchHits(for: "本文").map(\.source), [.transcript])
    XCTAssertEqual(voice.searchHits(for: "練習").map(\.source), [.title])
    XCTAssertTrue(voice.searchHits(for: "未取得").isEmpty)
    XCTAssertTrue(voice.searchHits(for: "  ").isEmpty)
  }

  func testSceneReplacementPreservesCustomAndLegacyTags() {
    let original = ["日記", "旅行", RecordingScene.meeting.rawValue]
    let updated = RecordingScene.replacingScene(in: original, with: .voicePractice)
    XCTAssertEqual(updated, ["日記", "旅行", RecordingScene.voicePractice.rawValue])
    XCTAssertEqual(RecordingScene.replacingScene(in: updated, with: nil), ["日記", "旅行"])
    XCTAssertNil(memo().scene)
    var legacy = memo(); legacy.tags = ["会議", "練習"]
    XCTAssertNil(legacy.scene, "Existing tags must not silently assign a new scene")
    XCTAssertEqual(PresetTag.storedValues, ["会議", "講義", "インタビュー", "アイデア", "日記", "練習", "議事録", "メモ"])
  }

  func testSceneFiltersIncludeLegacyPracticeAndUnsetRecordings() {
    var voice = memo()
    XCTAssertTrue(voice.matchesSceneFilter("unset"))
    XCTAssertFalse(voice.matchesSceneFilter("practice"))
    voice.tags = ["練習", "旅行"]
    XCTAssertTrue(voice.matchesSceneFilter("practice"))
    voice.tags = [RecordingScene.presentation.rawValue]
    XCTAssertTrue(voice.matchesSceneFilter("practice"))
    XCTAssertTrue(voice.matchesSceneFilter(RecordingScene.presentation.rawValue))
    XCTAssertFalse(voice.matchesSceneFilter(RecordingScene.meeting.rawValue))
    XCTAssertFalse(voice.matchesSceneFilter("unset"))
  }

  func testEditingScenePersistsThroughExistingTagRepository() async {
    var initial = PlaybackFeature.State()
    var voice = memo(); voice.tags = ["旅行", "会議"]
    initial.voiceMemos = [voice]
    let saved = LockIsolated<[String]>([])
    let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
      $0.voiceMemoRepository.updateTags = { _, tags in saved.setValue(tags) }
    }
    await store.send(.view(.setScene(id, .presentation))) {
      $0.voiceMemos[0].tags = ["旅行", "会議", RecordingScene.presentation.rawValue]
    }
    await store.finish()
    XCTAssertEqual(saved.value, ["旅行", "会議", RecordingScene.presentation.rawValue])
  }

  func testDeletedReminderTargetShowsRecoverableAlert() async {
    var initial = PlaybackFeature.State(); initial.pendingReviewMemoID = id
    let store = TestStore(initialState: initial) { PlaybackFeature() }
    await store.send(.memosLoaded([])) {
      $0.pendingReviewMemoID = nil
      $0.reviewTargetMissing = true
    }
  }

  func testReminderLoadsAndOpensTargetWithoutStartingPlayback() async {
    var initial = PlaybackFeature.State(); initial.pendingReviewMemoID = id
    let voice = memo()
    let store = TestStore(initialState: initial) { PlaybackFeature() }
    await store.send(.memosLoaded([voice])) {
      $0.pendingReviewMemoID = nil
      $0.voiceMemos = [voice]
      $0.selectedMemoForDetails = self.id
      $0.showDetailSheet = true
    }
    XCTAssertNil(store.state.currentPlayingMemo)
  }

  func testDeleteCancelsOnlySelectedRecordingReminder() async {
    var initial = PlaybackFeature.State(); initial.voiceMemos = [memo()]
    initial.selectedMemoForDeletion = id; initial.showDeleteConfirmation = true
    let cancelled = LockIsolated<[UUID]>([])
    let store = TestStore(initialState: initial) { PlaybackFeature() } withDependencies: {
      $0.voiceMemoRepository.delete = { _ in }
      $0.reviewReminder.cancel = { id in cancelled.withValue { $0.append(id) } }
    }
    await store.send(.view(.confirmDelete)) {
      $0.voiceMemos = []
      $0.selectedMemoForDeletion = nil
      $0.showDeleteConfirmation = false
    }
    await store.receive(\.delegate)
    XCTAssertEqual(cancelled.value, [id])
  }

  func testNotificationRoutesToSelectedRecordingWithoutGeneratingContent() async {
    let voice = memo()
    let row = VoiceMemoRepositoryClient.VoiceMemoVoice(
      uuid: voice.id, date: voice.date, duration: voice.duration, title: voice.title,
      url: voice.url, text: voice.text, timestampedText: nil,
      aiMeetingMinutesText: voice.aiMeetingMinutesText, fileFormat: voice.fileFormat,
      samplingFrequency: voice.samplingFrequency, quantizationBitDepth: voice.quantizationBitDepth,
      numberOfChannels: voice.numberOfChannels
    )
    let store = TestStore(initialState: VoiceAppFeature.State()) { VoiceAppFeature() } withDependencies: {
      $0.voiceMemoRepository.selectAllData = { [row] }
    }
    await store.send(.view(.openReviewReminder(id))) { $0.selectedTab = 1 }
    await store.receive(\.playbackFeature) { $0.playbackFeature.pendingReviewMemoID = self.id }
    await store.receive(\.playbackFeature) {
      $0.playbackFeature.pendingReviewMemoID = nil
      $0.playbackFeature.voiceMemos = [voice]
      $0.playbackFeature.selectedMemoForDetails = self.id
      $0.playbackFeature.showDetailSheet = true
    }
  }

  func testNotificationDoesNotInterruptRecording() async {
    var initial = VoiceAppFeature.State(); initial.recordingFeature.recordingState = .recording
    let store = TestStore(initialState: initial) { VoiceAppFeature() }
    await store.send(.view(.openReviewReminder(id))) {
      $0.queuedReviewMemoID = self.id
      $0.showRecordingLockAlert = true
    }
    XCTAssertEqual(store.state.selectedTab, 0)
  }
}
