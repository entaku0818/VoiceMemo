import SwiftUI
import ComposableArchitecture
import AVFoundation
import os.log

@Reducer
struct PlaybackFeature {
  // 文字起こしプレミアムプロンプトを表示する理由（文言出し分け用）
  enum TranscriptionPromptReason: Equatable {
    case adSkipped
    case freeLimitReached
  }

  @ObservableState
  struct State: Equatable {
    var voiceMemos: [VoiceMemo] = []
    var searchQuery: String = ""
    var lastSubmittedSearch: String?
    var lastLoggedSceneFilter = "all"
    var isLoading = false
    var currentPlayingMemo: VoiceMemo.ID?
    var playbackState: PlaybackState = .idle
    var currentTime: TimeInterval = 0
    var selectedMemoForDeletion: VoiceMemo.ID?
    var showDeleteConfirmation = false
    var editingMemoId: VoiceMemo.ID?
    var editingTitle: String = ""

    // Enhanced search properties
    var sortOption: SortOption = .dateDescending
    var durationFilter: DurationFilter = .all
    var showSearchFilters = false
    var sceneFilter = "all"
    var pendingReviewMemoID: UUID?
    var reviewTargetMissing = false
    var selectedMemoForDetails: VoiceMemo.ID?
    var showDetailSheet = false
    var showEnhancedDetailSheet = false

    // Audio Editor
    var audioEditorState: AudioEditorReducer.State?
    var showAudioEditor = false

    var justSavedMemoID: VoiceMemo.ID?
    var transcriptionSuggestion: VoiceMemo? {
      guard let justSavedMemoID, hasPurchasedPremium || hasFreeTranscriptionUnlockRemaining else { return nil }
      return voiceMemos.first { $0.id == justSavedMemoID && $0.aiTranscriptionText.isEmpty }
    }

    // Transcription (Gemini)
    var selectedMemoForTranscription: VoiceMemo.ID?
    var showTranscriptionSheet = false
    var showRewardedAdConfirmation = false
    var isRewardedAdInFlight = false
    var showTranscriptionPremiumPrompt = false
    var transcriptionPromptReason: TranscriptionPromptReason = .adSkipped
    // 広告視聴での無料アンロック回数（lifetime）。issue #207: 上限がなく無料で使い放題だった不具合の修正
    var adBasedTranscriptionUnlockCount: Int = {
      @Dependency(\.userDefaults) var userDefaults
      return userDefaults.adBasedTranscriptionUnlockCount()
    }()

    var hasFreeTranscriptionUnlockRemaining: Bool {
      adBasedTranscriptionUnlockCount < UserDefaultsClient.freeAdBasedTranscriptionLimit
    }

    // Apple transcription (timestampedText viewer)
    var selectedMemoForAppleTranscription: VoiceMemo.ID?
    var showAppleTranscriptionSheet = false

    // Combined transcription (Apple + AI)
    var selectedMemoForCombinedTranscription: VoiceMemo.ID?
    var showCombinedTranscriptionSheet = false

    // Tag picker
    var selectedMemoForTagPicker: VoiceMemo.ID?
    var showTagPicker = false

    // Playback speed
    var playSpeed: AudioPlayerClient.PlaybackSpeed = .normal

    // AB Loop
    var abLoopStart: TimeInterval? = nil
    var abLoopEnd: TimeInterval? = nil

    // Repeat
    var isRepeatOne = false

    // Premium / Paywall
    var hasPurchasedPremium = false
    var showPaywall = false

    // Volume boost (1.0 = no boost, up to 3.0)
    var volumeBoost: Float = {
      @Dependency(\.userDefaults) var userDefaults
      return userDefaults.playbackVolumeBoost()
    }()

  }

  struct VoiceMemo: Identifiable, Equatable {
    var id: UUID
    var title: String
    var date: Date
    var duration: TimeInterval
    var url: URL
    var text: String
    var timestampedText: String?
    var aiTranscriptionText: String = ""
    var aiMeetingMinutesText: String = ""
    var tags: [String] = []
    // Legacy compatibility fields
    var fileFormat: String
    var samplingFrequency: Double
    var quantizationBitDepth: Int
    var numberOfChannels: Int
    var fileSize: Int64 = 0

    init(
      id: UUID = UUID(),
      title: String,
      date: Date,
      duration: TimeInterval,
      url: URL,
      text: String = "",
      timestampedText: String? = nil,
      aiTranscriptionText: String = "",
      aiMeetingMinutesText: String = "",
      tags: [String] = [],
      fileFormat: String = "",
      samplingFrequency: Double = 44100.0,
      quantizationBitDepth: Int = 16,
      numberOfChannels: Int = 2,
      fileSize: Int64 = 0
    ) {
      self.id = id
      self.title = title
      self.date = date
      self.duration = duration
      self.url = url
      self.text = text
      self.timestampedText = timestampedText
      self.aiTranscriptionText = aiTranscriptionText
      self.aiMeetingMinutesText = aiMeetingMinutesText
      self.tags = tags
      self.fileFormat = fileFormat
      self.samplingFrequency = samplingFrequency
      self.quantizationBitDepth = quantizationBitDepth
      self.numberOfChannels = numberOfChannels
      self.fileSize = fileSize
    }
  }

  enum Action: BindableAction {
    case binding(BindingAction<State>)
    case view(View)
    case delegate(DelegateAction)

    // Internal actions
    case memosLoaded([VoiceMemo])
    case playbackTimeUpdated(TimeInterval)
    case playbackFinished
    case audioPlayerDidFinish
    case audioEditor(AudioEditorReducer.Action)

    /// ロック画面/コントロールセンター（MPRemoteCommandCenter）からの操作。
    case nowPlayingCommand(NowPlayingCommand)

    enum NowPlayingCommand: Equatable, Sendable {
      case play
      case pause
      case togglePlayPause
      case seek(TimeInterval)
    }

    @CasePathable
    enum View {
      case onAppear
      case dismissTranscriptionSuggestion
      case refreshRequested
      case memoSelected(VoiceMemo.ID)
      case playPauseButtonTapped(VoiceMemo.ID)
      case stopButtonTapped
      case seekTo(TimeInterval)
      case deleteMemo(VoiceMemo.ID)
      case confirmDelete
      case cancelDelete
      case reloadData
      case updateTitle(VoiceMemo.ID, String)
      case startEditingTitle(VoiceMemo.ID)
      case cancelEditingTitle
      case saveEditingTitle
      case editingTitleChanged(String)

      // Enhanced search actions
      case setSortOption(SortOption)
      case setDurationFilter(DurationFilter)
      case toggleSearchFilters
      case setScene(VoiceMemo.ID, RecordingScene?)
      case searchSubmitted
      case searchResultOpened(VoiceMemo.ID, RecordingSearchHit.Source)
      case openReview(VoiceMemo.ID)

      // Detail view actions
      case showMemoDetails(VoiceMemo.ID)
      case hideDetailSheet
      case showEnhancedMemoDetails(VoiceMemo.ID)
      case hideEnhancedDetailSheet
      case showAppleTranscriptionFromDetail(VoiceMemo.ID)
      case showGeminiTranscriptionFromDetail(VoiceMemo.ID)
      case showCombinedTranscriptionFromDetail(VoiceMemo.ID)
      case hideCombinedTranscription

      // Audio Editor Actions
      case showAudioEditor(VoiceMemo.ID)
      case dismissAudioEditor

      // Transcription (Gemini)
      case showTranscription(VoiceMemo.ID)
      case hideTranscription
      case geminiTranscriptionSaved(VoiceMemo.ID, String)
      case confirmRewardedAd
      case cancelRewardedAd
      case rewardedAdCompleted
      case rewardedAdSkipped
      case dismissTranscriptionPremiumPrompt
      case upgradeFromTranscriptionPrompt

      // Apple transcription viewer
      case showAppleTranscription(VoiceMemo.ID)
      case hideAppleTranscription

      // Combined transcription viewer (Apple + AI)
      case showCombinedTranscription(VoiceMemo.ID)

      // Meeting minutes
      case meetingMinutesSaved(VoiceMemo.ID, String)

      // Tag actions
      case showTagPicker(VoiceMemo.ID)
      case hideTagPicker
      case toggleTag(VoiceMemo.ID, String)

      case setPlaySpeed(AudioPlayerClient.PlaybackSpeed)
      case onTapPlaySpeed

      // AB Loop actions
      case setABPointA
      case setABPointB
      case clearABLoop

      case toggleRepeatOne

      case volumeBoostChanged(Float)
      case volumeBoostApplied
    }

    enum DelegateAction: Equatable {
      case memoDeleted(VoiceMemo.ID)
      case showPaywall
      case showTranscriptionPaywall(TranscriptionPromptReason)
    }
  }

  enum CancelID: Hashable {
    case playback
  }

  @Dependency(\.audioPlayer) var audioPlayer
  @Dependency(\.continuousClock) var clock
  @Dependency(\.voiceMemoRepository) var voiceMemoRepository
  @Dependency(\.rewardedAdClient) var rewardedAdClient
  @Dependency(\.nowPlayingClient) var nowPlayingClient
  @Dependency(\.userDefaults) var userDefaults
  @Dependency(\.reviewReminder) var reviewReminder
  @Dependency(\.firebaseAnalytics) var analytics

  var body: some Reducer<State, Action> {
    BindingReducer()

    Reduce { state, action in
      switch action {
      case .binding(\.searchQuery):
        if state.lastSubmittedSearch != state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines) {
          state.lastSubmittedSearch = nil
        }
        return .none
      case .binding(\.sceneFilter):
        guard state.lastLoggedSceneFilter != state.sceneFilter else { return .none }
        state.lastLoggedSceneFilter = state.sceneFilter
        state.lastSubmittedSearch = nil
        if let filter = RecordingGrowthEvent.Filter(state.sceneFilter) { analytics.recordGrowth(.sceneFilter(filter)) }
        return .none
      case .binding:
        return .none

      case let .view(viewAction):
        switch viewAction {
        case .onAppear:
          // プレミアムユーザーにはリワード広告を出さないので、リクエスト自体を投げない。
          // 無料アンロックを使い切った人も同様。使い切ると startTranscriptionUnlockFlow は
          // アップグレード導線へ分岐し show() を一切呼ばないため、プリロードしても
          // 表示されることが無い（毎回の onAppear でリクエストだけ積み上がっていた）。
          guard !state.hasPurchasedPremium, state.hasFreeTranscriptionUnlockRemaining else {
            return loadMemos()
          }
          let preload = rewardedAdClient.preload
          return .merge(
            .run { _ in preload() },
            loadMemos()
          )

        case .dismissTranscriptionSuggestion:
          state.justSavedMemoID = nil
          return .none

        case .refreshRequested:
          state.isLoading = true
          return loadMemos()

        case let .memoSelected(id):
          if state.currentPlayingMemo == id {
            // 同じメモが選択された場合は再生/一時停止を切り替え
            return .send(.view(.playPauseButtonTapped(id)))
          } else {
            // 別のメモが選択された場合は新しいメモを再生
            state.currentPlayingMemo = id
            state.playbackState = .playing
            state.currentTime = 0
            state.abLoopStart = nil
            state.abLoopEnd = nil

            if let memo = state.voiceMemos.first(where: { $0.id == id }) {
              recordPracticeRequest(memo)
              publishNowPlayingInfo(memo: memo, elapsedTime: 0, isPlaying: true)
              return startPlayback(url: memo.url, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost, practice: RecordingGrowthEvent.Scene.practice(memo))
            }
          }
          return .none

        case let .playPauseButtonTapped(id):
          if state.currentPlayingMemo == id {
            if state.playbackState == .playing {
              state.playbackState = .paused
              if let memo = state.voiceMemos.first(where: { $0.id == id }) {
                publishNowPlayingInfo(memo: memo, elapsedTime: state.currentTime, isPlaying: false)
              }
              return .run { _ in await audioPlayer.pause() }
            } else if state.playbackState == .paused {
              // ロック画面等で一時停止していた場合は、同じ位置から再開する
              state.playbackState = .playing
              if let memo = state.voiceMemos.first(where: { $0.id == id }) {
                recordPracticeRequest(memo)
                publishNowPlayingInfo(memo: memo, elapsedTime: state.currentTime, isPlaying: true)
              }
              return .run { _ in await audioPlayer.resume() }
            } else {
              // 停止中の場合は再生開始
              state.playbackState = .playing
              if let memo = state.voiceMemos.first(where: { $0.id == id }) {
                recordPracticeRequest(memo)
                publishNowPlayingInfo(memo: memo, elapsedTime: 0, isPlaying: true)
                return startPlayback(url: memo.url, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost, practice: RecordingGrowthEvent.Scene.practice(memo))
              }
            }
          } else {
            // 新しいメモの再生開始
            state.currentPlayingMemo = id
            state.playbackState = .playing
            state.currentTime = 0
            state.abLoopStart = nil
            state.abLoopEnd = nil

            if let memo = state.voiceMemos.first(where: { $0.id == id }) {
              recordPracticeRequest(memo)
              publishNowPlayingInfo(memo: memo, elapsedTime: 0, isPlaying: true)
              return startPlayback(url: memo.url, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost, practice: RecordingGrowthEvent.Scene.practice(memo))
            }
          }
          return .none

        case .stopButtonTapped:
          state.playbackState = .idle
          state.currentPlayingMemo = nil
          state.currentTime = 0
          state.abLoopStart = nil
          state.abLoopEnd = nil
          nowPlayingClient.update(nil)
          return .merge(
            .cancel(id: CancelID.playback),
            .run { _ in try await audioPlayer.stop() }
          )

        case let .seekTo(time):
          guard time.isFinite,
                let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo })
          else { return .none }
          let position = min(max(time, 0), memo.duration)
          state.currentTime = position
          publishNowPlayingInfo(memo: memo, elapsedTime: position, isPlaying: state.playbackState == .playing)
          return .run { _ in await audioPlayer.seek(position) }

        case let .deleteMemo(id):
          state.selectedMemoForDeletion = id
          state.showDeleteConfirmation = true
          return .none

        case .confirmDelete:
          if let id = state.selectedMemoForDeletion {
            state.voiceMemos.removeAll { $0.id == id }
            if state.currentPlayingMemo == id {
              state.currentPlayingMemo = nil
              state.playbackState = .idle
              state.currentTime = 0
            }
            state.selectedMemoForDeletion = nil
            state.showDeleteConfirmation = false

            // データベースから削除
            return .run { send in
              await MainActor.run { voiceMemoRepository.delete(id) }
              reviewReminder.cancel(id)
              await send(.delegate(.memoDeleted(id)))
            }
          }
          return .none

        case .cancelDelete:
          state.selectedMemoForDeletion = nil
          state.showDeleteConfirmation = false
          return .none

        case .reloadData:
          return loadMemos()

        case let .updateTitle(id, newTitle):
          // ローカル状態も更新
          if let index = state.voiceMemos.firstIndex(where: { $0.id == id }) {
            state.voiceMemos[index].title = newTitle
          }

          // データベースでタイトルを更新
          return .run { _ in
            await MainActor.run { voiceMemoRepository.updateTitle(id, newTitle) }
          }

        case let .startEditingTitle(id):
          state.editingMemoId = id
          // 現在のタイトルを編集用テキストとして設定
          if let memo = state.voiceMemos.first(where: { $0.id == id }) {
            state.editingTitle = memo.title
          }
          return .none

        case .cancelEditingTitle:
          state.editingMemoId = nil
          state.editingTitle = ""
          return .none

        case .saveEditingTitle:
          if let editingId = state.editingMemoId {
            let trimmedTitle = state.editingTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalTitle = trimmedTitle.isEmpty ? String(localized: "無題の録音") : trimmedTitle

            // タイトルを更新
            return .send(.view(.updateTitle(editingId, finalTitle)))
              .concatenate(with: .send(.view(.cancelEditingTitle)))
          }
          return .none

        case let .editingTitleChanged(newTitle):
          state.editingTitle = newTitle
          return .none

        // Enhanced search actions
        case let .setScene(id, scene):
          guard let index = state.voiceMemos.firstIndex(where: { $0.id == id }) else { return .none }
          let tags = RecordingScene.replacingScene(in: state.voiceMemos[index].tags, with: scene)
          guard tags != state.voiceMemos[index].tags else { return .none }
          state.voiceMemos[index].tags = tags
          analytics.recordGrowth(.sceneSet(.init(scene)))
          return .run { _ in await voiceMemoRepository.updateTags(id, tags) }

        case .searchSubmitted:
          recordSearchIfNeeded(&state)
          return .none

        case let .searchResultOpened(id, source):
          guard let memo = state.voiceMemos.first(where: { $0.id == id }),
                memo.searchHits(for: state.searchQuery).contains(where: { $0.source == source }) else { return .none }
          recordSearchIfNeeded(&state)
          analytics.recordGrowth(.searchOpened(source))
          return .none

        case let .openReview(id):
          state.pendingReviewMemoID = id
          state.searchQuery = ""
          state.lastSubmittedSearch = nil
          state.sceneFilter = "all"
          state.lastLoggedSceneFilter = "all"
          state.durationFilter = .all
          return loadMemos()

        case let .setSortOption(option):
          state.sortOption = option
          return .none

        case let .setDurationFilter(filter):
          if state.durationFilter != filter { state.lastSubmittedSearch = nil }
          state.durationFilter = filter
          return .none

        case .toggleSearchFilters:
          state.showSearchFilters.toggle()
          return .none

        case let .showMemoDetails(id):
          state.selectedMemoForDetails = id
          state.showDetailSheet = true
          return .none

        case .hideDetailSheet:
          state.selectedMemoForDetails = nil
          state.showDetailSheet = false
          return .none

        case let .showAppleTranscriptionFromDetail(memoID):
          state.showDetailSheet = false
          state.selectedMemoForDetails = nil
          state.selectedMemoForAppleTranscription = memoID
          state.showAppleTranscriptionSheet = true
          return .none

        case let .showGeminiTranscriptionFromDetail(memoID):
          guard !state.isRewardedAdInFlight else { return .none }
          state.showDetailSheet = false
          state.selectedMemoForDetails = nil
          state.selectedMemoForTranscription = memoID
          return startTranscriptionUnlockFlow(state: &state)

        case let .showCombinedTranscriptionFromDetail(memoID):
          state.showDetailSheet = false
          state.selectedMemoForDetails = nil
          state.selectedMemoForCombinedTranscription = memoID
          state.showCombinedTranscriptionSheet = true
          return .none

        case .hideCombinedTranscription:
          state.showCombinedTranscriptionSheet = false
          state.selectedMemoForCombinedTranscription = nil
          return .none

        case let .showEnhancedMemoDetails(id):
          state.selectedMemoForDetails = id
          state.showEnhancedDetailSheet = true
          return .none

        case .hideEnhancedDetailSheet:
          state.selectedMemoForDetails = nil
          state.showEnhancedDetailSheet = false
          return .none

        case let .showAudioEditor(memoID):
          // 課金チェック
          guard state.hasPurchasedPremium else {
            return .send(.delegate(.showPaywall))
          }

          guard let memo = state.voiceMemos.first(where: { $0.id == memoID }) else {
            return .none
          }

          state.audioEditorState = AudioEditorReducer.State(
            memoID: memo.id,
            audioURL: memo.url,
            originalTitle: memo.title,
            duration: memo.duration
          )
          state.showAudioEditor = true
          return .none

        case .dismissAudioEditor:
          state.showAudioEditor = false
          state.audioEditorState = nil
          return .none

        case let .showTranscription(memoID):
          guard !state.isRewardedAdInFlight else { return .none }
          state.selectedMemoForTranscription = memoID
          return startTranscriptionUnlockFlow(state: &state)

        case .confirmRewardedAd:
          // The alert binding may already be false when SwiftUI sends its button action.
          guard !state.isRewardedAdInFlight, !state.showTranscriptionSheet,
                state.selectedMemoForTranscription != nil else { return .none }
          state.showRewardedAdConfirmation = false
          guard !state.hasPurchasedPremium else {
            state.showTranscriptionSheet = true
            return .none
          }
          guard state.hasFreeTranscriptionUnlockRemaining else {
            return startTranscriptionUnlockFlow(state: &state)
          }
          state.isRewardedAdInFlight = true
          return .run { send in
            await rewardedAdClient.show(
              { Task { @MainActor in send(.view(.rewardedAdCompleted)) } },
              { Task { @MainActor in send(.view(.rewardedAdSkipped)) } }
            )
          }

        case .cancelRewardedAd:
          guard !state.isRewardedAdInFlight else { return .none }
          state.showRewardedAdConfirmation = false
          state.selectedMemoForTranscription = nil
          return .none

        case .rewardedAdCompleted:
          guard state.isRewardedAdInFlight, state.selectedMemoForTranscription != nil else { return .none }
          state.isRewardedAdInFlight = false
          state.adBasedTranscriptionUnlockCount += 1
          userDefaults.setAdBasedTranscriptionUnlockCount(state.adBasedTranscriptionUnlockCount)
          state.showTranscriptionSheet = true
          return .none

        case .rewardedAdSkipped:
          guard state.isRewardedAdInFlight else { return .none }
          state.isRewardedAdInFlight = false
          state.selectedMemoForTranscription = nil
          state.transcriptionPromptReason = .adSkipped
          state.showTranscriptionPremiumPrompt = true
          return .none

        case .dismissTranscriptionPremiumPrompt:
          state.showTranscriptionPremiumPrompt = false
          return .none

        case .upgradeFromTranscriptionPrompt:
          state.showTranscriptionPremiumPrompt = false
          return .send(.delegate(.showTranscriptionPaywall(state.transcriptionPromptReason)))

        case .hideTranscription:
          state.showTranscriptionSheet = false
          state.selectedMemoForTranscription = nil
          return .none

        case let .geminiTranscriptionSaved(memoID, text):
          if state.justSavedMemoID == memoID { state.justSavedMemoID = nil }
          state.showTranscriptionSheet = false
          state.selectedMemoForTranscription = nil
          guard let idx = state.voiceMemos.firstIndex(where: { $0.id == memoID }) else {
            return .none
          }
          state.voiceMemos[idx].aiTranscriptionText = text
          let memo = state.voiceMemos[idx]
          return .run { _ in
            await MainActor.run {
              voiceMemoRepository.update(VoiceMemoRepositoryClient.VoiceMemoVoice(
                uuid: memo.id,
                date: memo.date,
                duration: memo.duration,
                title: memo.title,
                url: memo.url,
                text: memo.text,
                timestampedText: memo.timestampedText,
                aiTranscriptionText: memo.aiTranscriptionText,
                aiMeetingMinutesText: memo.aiMeetingMinutesText,
                fileFormat: memo.fileFormat,
                samplingFrequency: memo.samplingFrequency,
                quantizationBitDepth: memo.quantizationBitDepth,
                numberOfChannels: memo.numberOfChannels,
                tags: memo.tags
              ))
            }
          }

        case let .meetingMinutesSaved(memoID, text):
          guard let idx = state.voiceMemos.firstIndex(where: { $0.id == memoID }) else {
            return .none
          }
          state.voiceMemos[idx].aiMeetingMinutesText = text
          let id = memoID
          return .run { _ in
            await MainActor.run {
              voiceMemoRepository.updateMeetingMinutes(id, text)
            }
          }

        case let .showAppleTranscription(memoID):
          state.selectedMemoForAppleTranscription = memoID
          state.showAppleTranscriptionSheet = true
          return .none

        case .hideAppleTranscription:
          state.showAppleTranscriptionSheet = false
          state.selectedMemoForAppleTranscription = nil
          return .none

        case let .showCombinedTranscription(memoID):
          state.selectedMemoForCombinedTranscription = memoID
          state.showCombinedTranscriptionSheet = true
          return .none

        case let .showTagPicker(memoID):
          state.selectedMemoForTagPicker = memoID
          state.showTagPicker = true
          return .none

        case .hideTagPicker:
          state.showTagPicker = false
          state.selectedMemoForTagPicker = nil
          return .none

        case let .toggleTag(memoID, tag):
          guard let idx = state.voiceMemos.firstIndex(where: { $0.id == memoID }) else { return .none }
          if state.voiceMemos[idx].tags.contains(tag) {
            state.voiceMemos[idx].tags.removeAll { $0 == tag }
          } else {
            state.voiceMemos[idx].tags.append(tag)
          }
          let newTags = state.voiceMemos[idx].tags
          return .run { _ in
            await voiceMemoRepository.updateTags(memoID, newTags)
          }

        case .onTapPlaySpeed:
          return .send(.view(.setPlaySpeed(state.playSpeed.next())))

        case let .setPlaySpeed(speed):
          state.playSpeed = speed
          guard state.currentPlayingMemo != nil else { return .none }
          return .run { _ in await audioPlayer.setSpeed(speed) }

        case .setABPointA:
          state.abLoopStart = state.currentTime
          // If B point is at or before new A, clear it
          if let end = state.abLoopEnd, end <= state.currentTime {
            state.abLoopEnd = nil
          }
          return .none

        case .setABPointB:
          // Only set B if A is set and current time is after A
          guard let start = state.abLoopStart, state.currentTime > start else {
            return .none
          }
          state.abLoopEnd = state.currentTime
          return .none

        case .clearABLoop:
          state.abLoopStart = nil
          state.abLoopEnd = nil
          return .none

        case .toggleRepeatOne:
          state.isRepeatOne.toggle()
          return .none

        case let .volumeBoostChanged(boost):
          state.volumeBoost = boost
          userDefaults.setPlaybackVolumeBoost(boost)
          return .none

        case .volumeBoostApplied:
          guard state.playbackState == .playing,
                let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo })
          else { return .none }
          return startPlayback(url: memo.url, startTime: state.currentTime, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost)
        }

      case let .memosLoaded(memos):
        if let id = state.pendingReviewMemoID {
          state.pendingReviewMemoID = nil
          if memos.contains(where: { $0.id == id }) {
            analytics.recordGrowth(.reminderOpened(.success))
            state.selectedMemoForDetails = id
            state.showDetailSheet = true
          } else {
            state.reviewTargetMissing = true
            analytics.recordGrowth(.reminderOpened(.missing))
          }
        }

        // 重複チェック
        let ids = memos.map { $0.id }
        let uniqueIds = Set(ids)
        if ids.count != uniqueIds.count {
          AppLogger.playback.warning("Duplicate IDs detected! Total: \(ids.count), Unique: \(uniqueIds.count)")
          // 重複を除去
          var seen = Set<UUID>()
          let uniqueMemos = memos.filter { seen.insert($0.id).inserted }
          state.voiceMemos = uniqueMemos
          AppLogger.playback.warning("After dedup: \(uniqueMemos.count) memos")
        } else {
          state.voiceMemos = memos
        }
        state.isLoading = false
        return .none

      case let .playbackTimeUpdated(time):
        // ロック画面のNow Playing情報は1秒に1回だけ更新する（過剰な更新を避けるため）
        let previousSecond = Int(state.currentTime)
        state.currentTime = time
        if Int(time) != previousSecond,
           let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo }) {
          publishNowPlayingInfo(memo: memo, elapsedTime: time, isPlaying: state.playbackState == .playing)
        }
        // AB loop: seek back to A when current time reaches B
        if state.playbackState == .playing,
           let loopStart = state.abLoopStart,
           let loopEnd = state.abLoopEnd,
           time >= loopEnd,
           let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo }) {
          return startPlayback(url: memo.url, startTime: loopStart, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost)
        }
        return .none

      case .playbackFinished:
        state.playbackState = .idle
        state.currentPlayingMemo = nil
        state.currentTime = 0
        nowPlayingClient.update(nil)
        return .cancel(id: CancelID.playback)

      case .audioPlayerDidFinish:
        if state.isRepeatOne, let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo }) {
          publishNowPlayingInfo(memo: memo, elapsedTime: 0, isPlaying: true)
          return startPlayback(url: memo.url, startTime: 0, playSpeed: state.playSpeed, volumeBoost: state.volumeBoost)
        }
        return .send(.playbackFinished)

      case let .nowPlayingCommand(command):
        switch command {
        case .play:
          guard state.playbackState == .paused else { return .none }
          state.playbackState = .playing
          if let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo }) {
            publishNowPlayingInfo(memo: memo, elapsedTime: state.currentTime, isPlaying: true)
          }
          return .run { _ in await audioPlayer.resume() }

        case .pause:
          guard state.playbackState == .playing else { return .none }
          state.playbackState = .paused
          if let memo = state.voiceMemos.first(where: { $0.id == state.currentPlayingMemo }) {
            publishNowPlayingInfo(memo: memo, elapsedTime: state.currentTime, isPlaying: false)
          }
          return .run { _ in await audioPlayer.pause() }

        case .togglePlayPause:
          switch state.playbackState {
          case .playing:
            return .send(.nowPlayingCommand(.pause))
          case .paused:
            return .send(.nowPlayingCommand(.play))
          case .idle:
            return .none
          }

        case let .seek(time):
          guard state.currentPlayingMemo != nil else { return .none }
          return .send(.view(.seekTo(time)))
        }

      case .audioEditor(.save):
        // 編集完了時にPlaybackFeatureのデータを更新
        state.showAudioEditor = false
        state.audioEditorState = nil
        return .send(.view(.onAppear))

      case .audioEditor(.cancel):
        // 編集キャンセル時
        state.showAudioEditor = false
        state.audioEditorState = nil
        return .none

      case .audioEditor:
        return .none

      case .delegate:
        return .none
      }
    }
  }

  private func recordPracticeRequest(_ memo: VoiceMemo) {
    if let scene = RecordingGrowthEvent.Scene.practice(memo) { analytics.recordGrowth(.practicePlayback(scene, .requested)) }
  }

  private func recordSearchIfNeeded(_ state: inout State) {
    let query = state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty, state.lastSubmittedSearch != query else { return }
    state.lastSubmittedSearch = query // Local-only deduplication; never put this in a payload.
    let count = state.voiceMemos.filter {
      $0.matchesSceneFilter(state.sceneFilter) && state.durationFilter.matches(duration: $0.duration) && !$0.searchHits(for: query).isEmpty
    }.count
    analytics.recordGrowth(.searchExecuted(.init(count: count)))
  }

  private func loadMemos() -> Effect<Action> {
    .run { send in
      // データベースからデータを読み込み（Legacy形式で取得）
      let voiceMemoVoices = await MainActor.run { voiceMemoRepository.selectAllData() }

      let memos = voiceMemoVoices.map { voice in
        // 実際のファイルURLを検索（パスが変わっている可能性があるため）
        let actualURL = VoiceMemoFileManager.findAudioFile(for: voice.url, shouldMigrate: false) ?? voice.url

        // ファイルサイズを計算
        let fileSize: Int64 = {
          do {
            let attributes = try FileManager.default.attributesOfItem(atPath: actualURL.path)
            return attributes[.size] as? Int64 ?? 0
          } catch {
            return 0
          }
        }()

        return VoiceMemo(
          id: voice.uuid,
          title: voice.title.isEmpty ? String(localized: "無題の録音") : voice.title,
          date: voice.date,
          duration: voice.duration,
          url: actualURL,
          text: voice.text,
          timestampedText: voice.timestampedText,
          aiTranscriptionText: voice.aiTranscriptionText,
          aiMeetingMinutesText: voice.aiMeetingMinutesText,
          tags: voice.tags,
          fileFormat: voice.fileFormat,
          samplingFrequency: voice.samplingFrequency,
          quantizationBitDepth: voice.quantizationBitDepth,
          numberOfChannels: voice.numberOfChannels,
          fileSize: fileSize
        )
      }

      await send(.memosLoaded(memos))
    }
  }

  /// ロック画面/コントロールセンターのNow Playing情報を更新する。
  private func publishNowPlayingInfo(memo: VoiceMemo, elapsedTime: TimeInterval, isPlaying: Bool) {
    nowPlayingClient.update(
      NowPlayingInfo(title: memo.title, duration: memo.duration, elapsedTime: elapsedTime, isPlaying: isPlaying)
    )
  }

  // 文字起こしの利用可否を判定する。プレミアム会員は即座に、無料会員は広告視聴での
  // アンロック回数が上限（lifetime）に達していなければ広告フローへ、達していればアップグレード導線へ誘導する。
  private func startTranscriptionUnlockFlow(state: inout State) -> Effect<Action> {
    state.showRewardedAdConfirmation = false
    guard !state.hasPurchasedPremium else {
      state.showTranscriptionSheet = true
      return .none
    }
    guard state.hasFreeTranscriptionUnlockRemaining else {
      state.selectedMemoForTranscription = nil
      state.transcriptionPromptReason = .freeLimitReached
      state.showTranscriptionPremiumPrompt = true
      return .none
    }
    state.showRewardedAdConfirmation = true
    return .none
  }

  private func startPlayback(url: URL, startTime: TimeInterval = 0, playSpeed: AudioPlayerClient.PlaybackSpeed = .normal, volumeBoost: Float = 1.0, practice: RecordingGrowthEvent.Scene? = nil) -> Effect<Action> {
    .run { send in
      // 音声再生開始
      async let playback: Void = {
        do {
          let completed = try await audioPlayer.play(url, startTime, playSpeed, false, volumeBoost)
          guard !Task.isCancelled else { return }
          if let practice { analytics.recordGrowth(.practicePlayback(practice, completed ? .completed : .failed)) }
          await send(.audioPlayerDidFinish)
        } catch is CancellationError {
          // A replaced playback session must not reset the new session.
        } catch {
          guard !Task.isCancelled else { return }
          if let practice { analytics.recordGrowth(.practicePlayback(practice, .failed)) }
          await send(.playbackFinished)
        }
      }()

      // 再生時間の更新
      async let timeUpdates: Void = {
        for await _ in clock.timer(interval: .milliseconds(100)) {
          do {
            let currentTime = try await audioPlayer.getCurrentTime()
            await send(.playbackTimeUpdated(currentTime))
          } catch {
            // エラーが発生した場合は更新を停止
            break
          }
        }
      }()

      _ = await (playback, timeUpdates)
    }
    .cancellable(id: CancelID.playback, cancelInFlight: true)
  }
}

struct PlaybackView: View {
  @SwiftUI.Bindable var store: StoreOf<PlaybackFeature>
  var detailBannerFallbackUnitId: String?
  @Environment(\.verticalSizeClass) var verticalSizeClass
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var searchResult: RecordingSearchHit?

  private func send(_ action: PlaybackFeature.Action.View) {
    store.send(.view(action))
  }

  private var isCompactHeight: Bool {
    verticalSizeClass == .compact
  }

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        // Search Bar
        searchBarView

        // Voice Memos List
        voiceMemosListView
          .id(store.justSavedMemoID) // Show the new recording even if the list was scrolled.

        // Playback Controls (if playing)
        if store.currentPlayingMemo != nil {
          playbackControlsView
        }
      }
      .navigationTitle(String(localized: "録音ファイル", table: "Playback"))
      .alert(String(localized: "Recording unavailable", table: "Growth"), isPresented: $store.reviewTargetMissing) {
        Button(String(localized: "OK"), role: .cancel) { }
      } message: {
        Text(String(localized: "This recording may have been deleted. Choose another recording from the list.", table: "Growth"))
      }
      .onAppear {
        send(.onAppear)
      }
      .refreshable {
        send(.refreshRequested)
      }
      .alert(String(localized: "削除確認", table: "Playback"), isPresented: $store.showDeleteConfirmation) {
        Button(String(localized: "削除", table: "Playback"), role: .destructive) {
          send(.confirmDelete)
        }
        Button(String(localized: "キャンセル"), role: .cancel) {
          send(.cancelDelete)
        }
      } message: {
        if let selectedId = store.selectedMemoForDeletion,
           let memo = store.voiceMemos.first(where: { $0.id == selectedId }) {
          Text("\(memo.title)\n\(formatDate(memo.date))\n\(String(localized: "再生時間:", table: "Playback")) \(formatDuration(memo.duration))\n\n\(String(localized: "この録音を削除しますか？", table: "Playback"))")
        } else {
          Text(String(localized: "この録音ファイルを削除しますか？", table: "Playback"))
        }
      }
      .alert(String(localized: "広告を視聴して文字起こし", table: "Playback"), isPresented: $store.showRewardedAdConfirmation) {
        Button(String(localized: "広告を視聴する", table: "Playback")) {
          send(.confirmRewardedAd)
        }
        Button(String(localized: "キャンセル"), role: .cancel) {
          send(.cancelRewardedAd)
        }
      } message: {
        Text(String(localized: "広告を最後まで視聴すると、文字起こしを1回利用できます。視聴しない場合、無料利用回数は減りません。", table: "Playback"))
      }
      .alert(String(localized: "プレミアム機能", table: "Playback"), isPresented: $store.showTranscriptionPremiumPrompt) {
        Button(String(localized: "プレミアムにアップグレード", table: "Playback")) {
          send(.upgradeFromTranscriptionPrompt)
        }
        Button(String(localized: "キャンセル"), role: .cancel) {
          send(.dismissTranscriptionPremiumPrompt)
        }
      } message: {
        switch store.transcriptionPromptReason {
        case .adSkipped:
          Text(String(localized: "文字起こしはプレミアム会員なら無制限で利用できます。広告を視聴すると1回ご利用いただけます。", table: "Playback"))
        case .freeLimitReached:
          Text(String(localized: "無料でご利用いただける文字起こし（広告視聴で3回）を使い切りました。プレミアム会員に登録すると、引き続き無制限でご利用いただけます。7日間の無料トライアルもご利用いただけます。", table: "Playback"))
        }
      }
      .fullScreenCover(isPresented: $store.showDetailSheet) {
        if let selectedId = store.selectedMemoForDetails,
           let memo = store.voiceMemos.first(where: { $0.id == selectedId }) {
          VoiceMemoDetailView(
            memo: memo,
            onDismiss: { send(.hideDetailSheet) },
            onAISaved: { text in send(.geminiTranscriptionSaved(selectedId, text)) },
            bannerUnitId: VoiceMemoDetailView.bannerUnitId(
              configured: Bundle.main.object(forInfoDictionaryKey: "RECORD_DETAIL_ADMOB_KEY") as? String,
              fallback: detailBannerFallbackUnitId,
              isPremium: store.hasPurchasedPremium
            ),
            isActive: store.currentPlayingMemo == selectedId,
            isPlaying: store.currentPlayingMemo == selectedId && store.playbackState == .playing,
            currentTime: store.currentPlayingMemo == selectedId ? store.currentTime : 0,
            playSpeed: store.playSpeed,
            onPlayPause: { send(.playPauseButtonTapped(selectedId)) },
            onSeek: { if store.currentPlayingMemo == selectedId { send(.seekTo($0)) } },
            onSpeedChange: { send(.setPlaySpeed($0)) },
            onSetScene: { send(.setScene(selectedId, $0)) }
          )
        }
      }
      .fullScreenCover(isPresented: $store.showTranscriptionSheet) {
        if let memoID = store.selectedMemoForTranscription,
           let memo = store.voiceMemos.first(where: { $0.id == memoID }) {
          TranscriptionView(
            store: Store(initialState: TranscriptionFeature.State(audioURL: memo.url)) {
              TranscriptionFeature()
            },
            onSaved: { text in send(.geminiTranscriptionSaved(memoID, text)) },
            onDismiss: { send(.hideTranscription) }
          )
        }
      }
      .fullScreenCover(isPresented: $store.showAppleTranscriptionSheet) {
        if let memoID = store.selectedMemoForAppleTranscription,
           let memo = store.voiceMemos.first(where: { $0.id == memoID }) {
          AppleTranscriptionView(memo: memo) {
            send(.hideAppleTranscription)
          }
        }
      }
      .fullScreenCover(isPresented: $store.showCombinedTranscriptionSheet) {
        if let memoID = store.selectedMemoForCombinedTranscription,
           let memo = store.voiceMemos.first(where: { $0.id == memoID }) {
          CombinedTranscriptionView(
            memo: memo,
            hasPurchasedPremium: store.hasPurchasedPremium,
            onDismiss: { send(.hideCombinedTranscription) },
            onAISaved: { text in send(.geminiTranscriptionSaved(memoID, text)) },
            onMeetingMinutesSaved: { text in send(.meetingMinutesSaved(memoID, text)) }
          )
        }
      }
      .sheet(item: $searchResult) { hit in
        NavigationStack {
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
              Text(hit.source.label).font(.headline)
              Text(hit.content).textSelection(.enabled)
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
          }
            .navigationTitle(hit.recordingTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
              ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "閉じる")) { searchResult = nil }
              }
              ToolbarItem(placement: .bottomBar) {
                ShareLink(item: hit.content) { Label(String(localized: "共有"), systemImage: "square.and.arrow.up") }
              }
            }
        }
      }
      .sheet(isPresented: $store.showTagPicker) {
        if let memoID = store.selectedMemoForTagPicker,
           let memo = store.voiceMemos.first(where: { $0.id == memoID }) {
          TagPickerView(
            memo: memo,
            onToggle: { tag in store.send(.view(.toggleTag(memoID, tag))) },
            onDone: { store.send(.view(.hideTagPicker)) }
          )
          .presentationDetents([.medium])
        }
      }
      .fullScreenCover(isPresented: $store.showAudioEditor) {
        if store.audioEditorState != nil {
          AudioEditorView(
            store: Store(initialState: store.audioEditorState!) {
              AudioEditorReducer()
            }
          )
        }
      }
    }
  }

    // 修正版: searchBarView を小さなサブビューに分割

    private var searchBarView: some View {
        VStack(spacing: 8) {
            searchInputSection

            if store.showSearchFilters {
                searchFiltersSection
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    // MARK: - Search Input Section
    private var searchInputSection: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.gray)

            TextField(String(localized: "録音を検索..."), text: $store.searchQuery)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.search)
                .onSubmit { send(.searchSubmitted) }

            searchFilterToggleButton
        }
    }

    private var searchFilterToggleButton: some View {
        Button {
            send(.toggleSearchFilters)
        } label: {
            Image(systemName: store.showSearchFilters ?
                  "line.3.horizontal.decrease.circle.fill" :
                  "line.3.horizontal.decrease.circle")
                .foregroundColor(.accentColor)
                .font(.title2)
        }
        .accessibilityLabel(String(localized: "Search filters", table: "Growth"))
        .accessibilityIdentifier("search-filter-toggle")
    }

    // MARK: - Search Filters Section
    private var searchFiltersSection: some View {
        VStack(spacing: 12) {
            sortOptionsSection
            filterOptionsRow
            sceneFilterView
            resultsCountView
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Sort Options
    private var sortOptionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "並び順", table: "Playback"))
                .font(.caption)
                .foregroundColor(.secondary)

            sortOptionsScrollView
        }
    }

    private var sortOptionsScrollView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SortOption.allCases, id: \.self) { option in
                    sortOptionButton(option)
                }
            }
            .padding(.horizontal, 1)
        }
    }

    private func sortOptionButton(_ option: SortOption) -> some View {
        Button {
            send(.setSortOption(option))
        } label: {
            Text(option.displayName)
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(sortOptionBackgroundColor(for: option))
                .foregroundColor(sortOptionForegroundColor(for: option))
                .cornerRadius(8)
        }
    }

    private func sortOptionBackgroundColor(for option: SortOption) -> Color {
        store.sortOption == option ? Color.accentColor : Color(.systemGray6)
    }

    private func sortOptionForegroundColor(for option: SortOption) -> Color {
        store.sortOption == option ? .white : .primary
    }

    // MARK: - Filter Options Row
    private var filterOptionsRow: some View {
        HStack {
            Spacer()
            durationFilterMenu
        }
    }

    private var durationFilterMenu: some View {
        Menu {
            ForEach(DurationFilter.allCases, id: \.self) { filter in
                durationFilterMenuItem(filter)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "clock")
                Text(store.durationFilter.displayName)
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(.systemGray6))
            .foregroundColor(.primary)
            .cornerRadius(8)
        }
    }

    private func durationFilterMenuItem(_ filter: DurationFilter) -> some View {
        Button {
            send(.setDurationFilter(filter))
        } label: {
            HStack {
                Text(filter.displayName)
                if store.durationFilter == filter {
                    Image(systemName: "checkmark")
                }
            }
        }
    }

    private var sceneControlsLayout: AnyLayout {
      dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
        : AnyLayout(HStackLayout(spacing: 12))
    }

    private var sceneFilterView: some View {
      VStack(alignment: .leading, spacing: 6) {
        sceneControlsLayout {
          Text(String(localized: "Scene", table: "Growth")).font(.caption)
          Picker(String(localized: "Scene", table: "Growth"), selection: $store.sceneFilter) {
            Text(String(localized: "All recordings", table: "Growth")).tag("all")
            Text(String(localized: "Not set", table: "Growth")).tag("unset")
            Text(String(localized: "Practice recordings", table: "Growth")).tag("practice")
            ForEach(RecordingScene.allCases) { scene in Text(scene.title).tag(scene.rawValue) }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityIdentifier("scene-filter")
        }
        if store.sceneFilter == "practice" || RecordingScene(rawValue: store.sceneFilter)?.isPractice == true {
          Text(String(localized: "Play a recording, then adjust speed or set A and B to repeat a section.", table: "Growth"))
            .font(.caption).foregroundStyle(.secondary)
        }
      }
    }

    // MARK: - Results Count
    private var resultsCountView: some View {
        Group {
            if !store.voiceMemos.isEmpty {
                Text(String(format: String(localized: "%lld / %lld 件", table: "Playback"), filteredMemos.count, store.voiceMemos.count))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

  private func transcriptionSuggestion(for memo: PlaybackFeature.VoiceMemo) -> some View {
    HStack(alignment: .top, spacing: 8) {
      VStack(alignment: .leading, spacing: 4) {
        Text(String(localized: "録音を保存しました。"))
          .font(.headline)
        Text(memo.title)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Button {
          send(.showTranscription(memo.id))
        } label: {
          Label(
            store.hasPurchasedPremium
              ? String(localized: "Gemini AIで文字起こし")
              : String(localized: "広告を視聴して文字起こし", table: "Playback"),
            systemImage: "waveform.badge.mic"
          )
          .font(.subheadline.bold())
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
          .frame(minHeight: 44)
        }
        .disabled(store.isRewardedAdInFlight)
        .accessibilityIdentifier("recording.saved.transcribe")
      }
      Spacer(minLength: 0)
      Button {
        send(.dismissTranscriptionSuggestion)
      } label: {
        Image(systemName: "xmark").frame(width: 44, height: 44)
      }
      .foregroundStyle(.secondary)
      .accessibilityLabel(String(localized: "閉じる"))
    }
    .padding(.leading, 16)
    .padding(.vertical, 8)
    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
  }

  private var voiceMemosListView: some View {
    List {
      if let memo = store.transcriptionSuggestion {
        transcriptionSuggestion(for: memo)
          .buttonStyle(.borderless)
          .listRowSeparator(.hidden)
      }
      ForEach(filteredMemos) { memo in
        VStack(alignment: .leading, spacing: 8) {
        VoiceMemoRow(
          memo: memo,
          isPlaying: store.currentPlayingMemo == memo.id && store.playbackState == .playing,
          isPaused: store.currentPlayingMemo == memo.id && store.playbackState == .paused,
          currentTime: store.currentPlayingMemo == memo.id ? store.currentTime : 0,
          isEditing: store.editingMemoId == memo.id,
          editingTitle: store.editingTitle
        ) {
          send(.memoSelected(memo.id))
        } onPlayPause: {
          send(.playPauseButtonTapped(memo.id))
        } onDelete: {
          send(.deleteMemo(memo.id))
        } onStartEdit: {
          send(.startEditingTitle(memo.id))
        } onCancelEdit: {
          send(.cancelEditingTitle)
        } onSaveEdit: {
          send(.saveEditingTitle)
        } onEditingChanged: { newTitle in
          send(.editingTitleChanged(newTitle))
        } onInfoTap: {
          send(.showMemoDetails(memo.id))
        } onEditAudio: {
          send(.showAudioEditor(memo.id))
        } onTranscribe: {
          send(.showTranscription(memo.id))
        } onEditTags: {
          send(.showTagPicker(memo.id))
        } onShowAppleTranscription: {
          send(.showAppleTranscription(memo.id))
        } onShowCombinedTranscription: {
          send(.showCombinedTranscription(memo.id))
        }
        ForEach(memo.searchHits(for: store.searchQuery)) { hit in
          Button {
            send(.searchResultOpened(memo.id, hit.source))
            if hit.source == .title { send(.showMemoDetails(memo.id)) } else { searchResult = hit }
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              Text(hit.source.label).font(.caption.bold())
              Text(hit.excerpt).font(.caption).lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("search-hit-" + memo.id.uuidString + "-" + hit.source.rawValue)
        }
        }
      }
    }
    .listStyle(.plain)
    .overlay {
      if store.isLoading {
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(Color.black.opacity(0.1))
      }
    }
  }

  private var playbackControlsView: some View {
    VStack(spacing: isCompactHeight ? 4 : 12) {
      Divider()

      if let currentMemo = store.voiceMemos.first(where: { $0.id == store.currentPlayingMemo }) {
        Button { send(.showMemoDetails(currentMemo.id)) } label: {
          Label(String(localized: "詳細情報", table: "Playback"), systemImage: "chevron.up")
        }
        if isCompactHeight {
          // 横画面用コンパクトレイアウト
          HStack(spacing: 12) {
            Button {
              send(.playPauseButtonTapped(currentMemo.id))
            } label: {
              Image(systemName: store.playbackState == .playing ? "pause.circle.fill" : "play.circle.fill")
                .font(.title2)
                .foregroundColor(.accentColor)
            }

            Button {
              send(.onTapPlaySpeed)
            } label: {
              Text(store.playSpeed.description)
                .font(.caption2)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.gray.opacity(0.2))
                .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 2) {
              Text(currentMemo.title.isEmpty ? String(localized: "無題の録音") : currentMemo.title)
                .font(.caption)
                .lineLimit(1)
              HStack {
                Text(formatDuration(store.currentTime))
                  .font(.caption2)
                  .monospacedDigit()
                Text("/")
                  .font(.caption2)
                Text(formatDuration(currentMemo.duration))
                  .font(.caption2)
                  .monospacedDigit()
              }
              .foregroundColor(.secondary)
            }

            Slider(
              value: Binding(
                get: { store.currentTime },
                set: { send(.seekTo($0)) }
              ),
              in: 0...max(currentMemo.duration, 0.001)
            )
            .frame(maxWidth: 200)

            Button {
              send(.stopButtonTapped)
            } label: {
              Image(systemName: "xmark.circle.fill")
                .font(.title3)
                .foregroundColor(.secondary)
            }
          }
          .padding(.horizontal)
          .padding(.vertical, 4)
        } else {
          // 縦画面用通常レイアウト
          VStack(spacing: 8) {
            HStack {
              VStack(alignment: .leading) {
                Text(currentMemo.title.isEmpty ? String(localized: "無題の録音") : currentMemo.title)
                  .font(.headline)
                  .lineLimit(1)
                Text(formatDate(currentMemo.date))
                  .font(.caption)
                  .foregroundColor(.secondary)
              }

              Spacer()

              Button {
                send(.stopButtonTapped)
              } label: {
                Image(systemName: "xmark.circle.fill")
                  .font(.title2)
                  .foregroundColor(.secondary)
              }
            }

            VStack(spacing: 4) {
              Slider(
                value: Binding(
                  get: { store.currentTime },
                  set: { send(.seekTo($0)) }
                ),
                in: 0...max(currentMemo.duration, 0.001)
              )

              HStack {
                Text(formatDuration(store.currentTime))
                  .font(.caption)
                  .monospacedDigit()

                Spacer()

                Text(formatDuration(currentMemo.duration))
                  .font(.caption)
                  .monospacedDigit()
              }
              .foregroundColor(.secondary)
            }

            HStack(spacing: 16) {
              Button {
                send(.onTapPlaySpeed)
              } label: {
                Text(store.playSpeed.description)
                  .font(.caption)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(Color.gray.opacity(0.2))
                  .clipShape(Capsule())
              }

              // AB Loop buttons
              Button {
                send(.setABPointA)
              } label: {
                let aLabel = store.abLoopStart.map { "A:\(formatDuration($0))" } ?? "A"
                let aColor = store.abLoopStart != nil ? Color.orange.opacity(0.3) : Color.gray.opacity(0.2)
                Text(aLabel)
                  .font(.caption)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(aColor)
                  .clipShape(Capsule())
              }

              Button {
                send(.setABPointB)
              } label: {
                let bLabel = store.abLoopEnd.map { "B:\(formatDuration($0))" } ?? "B"
                let bColor = store.abLoopEnd != nil ? Color.blue.opacity(0.3) : Color.gray.opacity(0.2)
                Text(bLabel)
                  .font(.caption)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(bColor)
                  .clipShape(Capsule())
              }

              if store.abLoopStart != nil || store.abLoopEnd != nil {
                Button {
                  send(.clearABLoop)
                } label: {
                  Image(systemName: "repeat.1.circle")
                    .font(.caption)
                    .foregroundColor(.orange)
                }
              }

              Button {
                send(.toggleRepeatOne)
              } label: {
                Image(systemName: store.isRepeatOne ? "repeat.1" : "repeat")
                  .font(.body)
                  .foregroundColor(store.isRepeatOne ? .accentColor : .secondary)
              }

              Button {
                send(.playPauseButtonTapped(currentMemo.id))
              } label: {
                Image(systemName: store.playbackState == .playing ? "pause.circle.fill" : "play.circle.fill")
                  .font(.largeTitle)
                  .foregroundColor(.accentColor)
              }
            }

            HStack(spacing: 8) {
              Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundColor(.secondary)
              Slider(
                value: Binding(
                  get: { Double(store.volumeBoost) },
                  set: { send(.volumeBoostChanged(Float($0))) }
                ),
                in: 1.0...3.0
              ) { editing in
                if !editing {
                  send(.volumeBoostApplied)
                }
              }
              Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundColor(.secondary)
              Text(String(format: "%.1fx", store.volumeBoost))
                .font(.caption2)
                .monospacedDigit()
                .frame(width: 32)
            }
            .padding(.horizontal)
          }
          .padding()
        }
      }
    }
    .background(Color(.systemBackground))
  }

  private var filteredMemos: [PlaybackFeature.VoiceMemo] {
    var memos = store.voiceMemos

    // Apply text search filter
    if !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      memos = memos.filter { !$0.searchHits(for: store.searchQuery).isEmpty }
    }

    memos = memos.filter { $0.matchesSceneFilter(store.sceneFilter) }

    // Apply duration filter
    memos = memos.filter { store.durationFilter.matches(duration: $0.duration) }

    // Apply sorting
    switch store.sortOption {
    case .dateDescending:
      memos.sort { $0.date > $1.date }
    case .dateAscending:
      memos.sort { $0.date < $1.date }
    case .titleAscending:
      memos.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    case .durationDescending:
      memos.sort { $0.duration > $1.duration }
    case .durationAscending:
      memos.sort { $0.duration < $1.duration }
    }

    return memos
  }

  private func formatDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }

  private func formatDuration(_ duration: TimeInterval) -> String {
    let minutes = Int(duration) / 60
    let seconds = Int(duration) % 60
    return String(format: "%d:%02d", minutes, seconds)
  }
}

struct VoiceMemoRow: View {
  let memo: PlaybackFeature.VoiceMemo
  let isPlaying: Bool
  let isPaused: Bool
  let currentTime: TimeInterval
  let isEditing: Bool
  let editingTitle: String
  let onTap: () -> Void
  let onPlayPause: () -> Void
  let onDelete: () -> Void
  let onStartEdit: () -> Void
  let onCancelEdit: () -> Void
  let onSaveEdit: () -> Void
  let onEditingChanged: (String) -> Void
  let onInfoTap: () -> Void
  let onEditAudio: () -> Void
  let onTranscribe: () -> Void
  let onEditTags: () -> Void
  let onShowAppleTranscription: (() -> Void)?
  var onShowCombinedTranscription: (() -> Void)?

  @State private var convertedURL: URL?
  @State private var showPCShareSheet = false
  @State private var isConverting = false

  var body: some View {
    HStack(spacing: 12) {
      // Play/Pause Button
      Button(action: onPlayPause) {
        Image(systemName: playButtonIcon)
          .font(.system(size: 36))
          .foregroundColor(.accentColor)
          .frame(width: 48, height: 48)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(isPlaying ? String(localized: "一時停止") : String(localized: "再生"))

      // Memo Info - 2行レイアウト
      VStack(alignment: .leading, spacing: 6) {
        // 1行目: タイトル + 時間長
        if isEditing {
          HStack(spacing: 8) {
            TextField(String(localized: "タイトル"), text: Binding(
              get: { editingTitle },
              set: { onEditingChanged($0) }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.headline)
            .submitLabel(.done)
            .onSubmit {
              onSaveEdit()
            }

            Button(String(localized: "保存")) {
              onSaveEdit()
            }
            .font(.caption)
            .buttonStyle(.borderedProminent)
            .controlSize(.mini)

            Button(String(localized: "キャンセル")) {
              onCancelEdit()
            }
            .font(.caption)
            .buttonStyle(.bordered)
            .controlSize(.mini)
          }
        } else {
          HStack {
            HStack(spacing: 4) {
              Text(memo.title.isEmpty ? String(localized: "無題の録音") : memo.title)
                .font(.headline)
                .lineLimit(2)
            }

            Spacer()

            Text(formatDuration(memo.duration))
              .font(.subheadline)
              .foregroundColor(.secondary)
              .monospacedDigit()
          }
        }

        // タグバッジ行
        if !memo.tags.isEmpty {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
              ForEach(memo.tags, id: \.self) { tag in
                Text(PresetTag.displayName(for: tag))
                  .font(.caption2.bold())
                  .foregroundColor(tagColor(tag))
                  .padding(.horizontal, 7)
                  .padding(.vertical, 3)
                  .background(tagColor(tag).opacity(0.12))
                  .clipShape(Capsule())
              }
            }
          }
        }

        if let preview = memo.listPreview {
          Button {
            (onShowCombinedTranscription ?? onShowAppleTranscription ?? onInfoTap)()
          } label: {
            Text(preview)
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(2)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("transcript-" + memo.id.uuidString)
        }

        // 2行目: 日時 + メモ内容 + アクションボタン
        HStack(spacing: 8) {
          // 左側: 日時とメモテキスト
          VStack(alignment: .leading, spacing: 2) {
            Text(formatDate(memo.date))
              .font(.caption)
              .foregroundColor(.secondary)
          }

          Spacer()

          // 右側: メニューボタン
          Menu {
            Button(action: onStartEdit) {
              Label(String(localized: "タイトル"), systemImage: "pencil")
            }
            ShareLink(item: memo.url) {
              Label(String(localized: "共有", table: "Playback"), systemImage: "square.and.arrow.up")
            }

            Menu {
              Button {
                Task {
                  isConverting = true
                  convertedURL = try? await AudioExporter.convert(from: memo.url, to: .m4a)
                  if convertedURL != nil { showPCShareSheet = true }
                  isConverting = false
                }
              } label: {
                Label(String(localized: "Mac向け (M4A)", table: "Playback"), systemImage: "desktopcomputer")
              }
              Button {
                Task {
                  isConverting = true
                  convertedURL = try? await AudioExporter.convert(from: memo.url, to: .wav)
                  if convertedURL != nil { showPCShareSheet = true }
                  isConverting = false
                }
              } label: {
                Label(String(localized: "Windows向け (WAV)", table: "Playback"), systemImage: "pc")
              }
            } label: {
              if isConverting {
                Label(String(localized: "変換中...", table: "Playback"), systemImage: "hourglass")
              } else {
                Label(String(localized: "PC向けに共有", table: "Playback"), systemImage: "desktopcomputer")
              }
            }
            .disabled(isConverting)

            Button(action: onTranscribe) {
              Label(String(localized: "文字起こし"), systemImage: "text.bubble")
            }

            Button(action: onEditTags) {
              Label(String(localized: "タグを編集", table: "Playback"), systemImage: "tag")
            }

            Button(action: onInfoTap) {
              Label(String(localized: "詳細情報", table: "Playback"), systemImage: "info.circle")
            }

            Button(action: onEditAudio) {
              Label(String(localized: "音声編集"), systemImage: "waveform.path")
            }

            Divider()

            Button(role: .destructive, action: onDelete) {
              Label(String(localized: "削除", table: "Playback"), systemImage: "trash")
            }
          } label: {
            Image(systemName: "ellipsis.circle")
              .font(.title3)
              .foregroundColor(.secondary)
              .frame(width: 44, height: 44)
              .contentShape(Rectangle())
          }
          .accessibilityIdentifier("memo-menu-" + memo.id.uuidString)
          .sheet(isPresented: $showPCShareSheet) {
            if let url = convertedURL {
              ShareSheet(items: [url])
            }
          }
        }

        // Progress Bar (if playing)
        if isPlaying || isPaused {
          ProgressView(value: min(max(currentTime, 0), max(memo.duration, 0.01)), total: max(memo.duration, 0.01))
            .progressViewStyle(LinearProgressViewStyle(tint: .accentColor))
        }
      }
    }
    .padding(.vertical, 10)
    .padding(.horizontal, 8)
    .background((isPlaying || isPaused) ? Color.accentColor.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
    .contentShape(Rectangle())
    .onTapGesture(perform: onTap)
  }

  private var playButtonIcon: String {
    if isPlaying {
      return "pause.circle.fill"
    } else if isPaused {
      return "play.circle.fill"
    } else {
      return "play.circle"
    }
  }

  private func formatDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }

  private func formatDuration(_ duration: TimeInterval) -> String {
    let minutes = Int(duration) / 60
    let seconds = Int(duration) % 60
    return String(format: "%d:%02d", minutes, seconds)
  }

  private func tagColor(_ tag: String) -> Color {
    let palette: [Color] = [.blue, .orange, .green, .purple, .red, .teal, .indigo, .pink]
    let index = Int(tag.unicodeScalars.first?.value ?? 65) % palette.count
    return palette[index]
  }
}

// MARK: - Tag Picker View

struct TagPickerView: View {
  let memo: PlaybackFeature.VoiceMemo
  let onToggle: (String) -> Void
  let onDone: () -> Void

  private let presetTags = PresetTag.storedValues

  private let palette: [Color] = [.blue, .orange, .green, .purple, .red, .teal, .indigo, .pink]
  private func color(for tag: String) -> Color {
    palette[Int(tag.unicodeScalars.first?.value ?? 65) % palette.count]
  }

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 16) {
        Text(memo.title)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .padding(.horizontal)

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 10) {
          ForEach(presetTags, id: \.self) { tag in
            let selected = memo.tags.contains(tag)
            Button {
              onToggle(tag)
            } label: {
              Text(PresetTag.displayName(for: tag))
                .font(.subheadline.bold())
                .foregroundColor(selected ? .white : color(for: tag))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(selected ? color(for: tag) : color(for: tag).opacity(0.12))
                .clipShape(Capsule())
            }
          }
        }
        .padding(.horizontal)

        Spacer()
      }
      .padding(.top, 8)
      .navigationTitle(String(localized: "タグを編集", table: "Playback"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(String(localized: "完了")) { onDone() }
        }
      }
    }
  }
}

#Preview {
  PlaybackView(
    store: Store(initialState: PlaybackFeature.State()) {
      PlaybackFeature()
    }
  )
}
