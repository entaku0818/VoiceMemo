import SwiftUI
import ComposableArchitecture
import AVFoundation

@Reducer
struct RecordingFeature {
  enum CancelID { case recording }

  @ObservableState
  struct State: Equatable {
    var recordingState: RecordingState = .idle
    var duration: TimeInterval = 0
    var volumes: Float = -60
    var resultText: String = ""
    var tempTitle: String = ""
    var showTitleDialog = false
    var isLoading = false
    var audioPermission: AudioPermission = .notDetermined
    var waveFormHeights: [Float] = []
    /// 録音中のスクロール波形（メーター値の履歴）
    var waveform = RecordingWaveform()
    var recordingId = UUID()
    // 録音開始時の設定を保持
    var recordingFileFormat: String = ""
    var recordingSamplingFrequency: Double = 44100.0
    var recordingBitDepth: Int = 16
    var recordingChannels: Int = 1
    // プリセット
    var selectedPreset: RecordingPreset = .memo
    var noiseCancellationEnabled = true
    var autoGainControlEnabled = true
    // タイムスタンプ付き文字起こし
    var timestampedSegments: [TimestampedSegment] = []

    enum RecordingState: Equatable {
      case idle
      case recording
      case paused
      case encoding
    }

    enum AudioPermission: Equatable {
      case notDetermined
      case granted
      case denied
    }
  }

  enum Action: BindableAction {
    case binding(BindingAction<State>)
    case view(View)
    case delegate(DelegateAction)

    // Internal actions
    case audioRecorderDidFinish(TaskResult<Bool>)
    case timerUpdated(TimeInterval)
    case volumesUpdated(Float)
    /// レコーダー側の一時停止状態が変わった（他アプリの録音・電話などの割り込みで自動停止/再開したときに画面へ反映する）
    case recorderPauseStateChanged(isPaused: Bool)
    case resultTextUpdated(String)
    case waveFormHeightsUpdated([Float])
    case permissionResponse(Bool)
    case transcriptionCompleted(UUID, String?)

    enum View {
      case recordButtonTapped
      case stopButtonTapped
      case pauseResumeButtonTapped
      case saveWithTitle
      case skipTitle
      case onAppear
      case presetSelected(RecordingPreset)
      case noiseCancellationToggled(Bool)
      case autoGainControlToggled(Bool)
    }

    enum DelegateAction: Equatable {
      case recordingWillStart
      case recordingCompleted(RecordingResult)
    }
  }

  struct RecordingResult: Equatable {
    var savedMemoID: UUID? = nil
    let url: URL
    let duration: TimeInterval
    let title: String
    let date: Date
  }

  @Dependency(\.longRecordingAudioClient) var longRecordingAudioClient
  @Dependency(\.continuousClock) var clock
  @Dependency(\.uuid) var uuid
  @Dependency(\.voiceMemoRepository) var voiceMemoRepository
  @Dependency(\.liveActivityClient) var liveActivityClient
  @Dependency(\.appForeground) var appForeground
  @Dependency(\.userDefaults) var userDefaults

  var body: some Reducer<State, Action> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .binding:
        return .none

      case let .view(viewAction):
        switch viewAction {
        case .recordButtonTapped:
          return .run { send in
            let hasPermission = await longRecordingAudioClient.requestRecordPermission()
            await send(.permissionResponse(hasPermission))
          }

        case .stopButtonTapped:
          state.recordingState = .encoding
          state.showTitleDialog = true
          return .run { send in
            // バックグラウンドでは時間を画面に送っていないので、保存する長さは止める直前に取り直す
            let finalTime = await longRecordingAudioClient.currentTime()
            await send(.timerUpdated(finalTime))
            await longRecordingAudioClient.stopRecording()
            await liveActivityClient.endActivity()
          }
          .merge(with: .cancel(id: CancelID.recording))

        case .saveWithTitle:
          guard state.recordingState == .encoding else { return .none }
          state.showTitleDialog = false
          // 録音開始時に保存した設定を使用
          let fileFormat = state.recordingFileFormat
          let recordingUrl = createRecordingURL(with: state.recordingId, fileFormat: fileFormat)
          let title = state.tempTitle.isEmpty ? String(localized: "無題の録音") : state.tempTitle
          let recordingDate = Date()
          let recordingId = state.recordingId

          // タイムスタンプ付き文字起こしをJSON化
          let segments = state.timestampedSegments
          let resultText = state.resultText
          let timestampedText: String?
          if !segments.isEmpty {
            let transcription = TimestampedTranscription(segments: segments, fullText: resultText)
            timestampedText = transcription.toJSON()
          } else {
            timestampedText = nil
          }

          // データベースに保存
          let recordingVoice = VoiceMemoRepositoryClient.RecordingVoice(
            uuid: recordingId,
            date: recordingDate,
            duration: state.duration,
            resultText: resultText,
            timestampedText: timestampedText,
            title: title,
            fileFormat: fileFormat,
            samplingFrequency: state.recordingSamplingFrequency,
            quantizationBitDepth: state.recordingBitDepth,
            numberOfChannels: state.recordingChannels,
            url: recordingUrl
          )
          let didSaveRecording = MainActor.assumeIsolated { voiceMemoRepository.insert(recordingVoice) }
          if didSaveRecording { PaywallTiming.saved(state.duration) }

          let result = RecordingResult(
            savedMemoID: didSaveRecording ? recordingId : nil,
            url: recordingUrl,
            duration: state.duration,
            title: title,
            date: recordingDate
          )
          state = State() // Reset state
          return .merge(
            .send(.delegate(.recordingCompleted(result))),
            .run { _ in
              guard didSaveRecording else { return }
              await longRecordingAudioClient.markRecordingSaved(recordingUrl)
            },
            .run { [timestampedText] send in
              guard timestampedText == nil else { return }
              guard userDefaults.isTranscriptionEnabled() else { return }
              if let (text, segs) = await longRecordingAudioClient.recognizeAudio(recordingUrl) {
                let transcription = TimestampedTranscription(segments: segs, fullText: text)
                await send(.transcriptionCompleted(recordingId, transcription.toJSON()))
              }
            }
          )

        case .skipTitle:
          guard state.recordingState == .encoding else { return .none }
          state.showTitleDialog = false
          // 録音開始時に保存した設定を使用
          let fileFormat = state.recordingFileFormat
          let recordingUrl = createRecordingURL(with: state.recordingId, fileFormat: fileFormat)
          let title = String(localized: "無題の録音")
          let recordingDate = Date()
          let recordingId = state.recordingId

          // タイムスタンプ付き文字起こしをJSON化
          let segments = state.timestampedSegments
          let resultText = state.resultText
          let timestampedText: String?
          if !segments.isEmpty {
            let transcription = TimestampedTranscription(segments: segments, fullText: resultText)
            timestampedText = transcription.toJSON()
          } else {
            timestampedText = nil
          }

          // データベースに保存
          let recordingVoice = VoiceMemoRepositoryClient.RecordingVoice(
            uuid: recordingId,
            date: recordingDate,
            duration: state.duration,
            resultText: resultText,
            timestampedText: timestampedText,
            title: title,
            fileFormat: fileFormat,
            samplingFrequency: state.recordingSamplingFrequency,
            quantizationBitDepth: state.recordingBitDepth,
            numberOfChannels: state.recordingChannels,
            url: recordingUrl
          )
          let didSaveRecording = MainActor.assumeIsolated { voiceMemoRepository.insert(recordingVoice) }
          if didSaveRecording { PaywallTiming.saved(state.duration) }

          let result = RecordingResult(
            savedMemoID: didSaveRecording ? recordingId : nil,
            url: recordingUrl,
            duration: state.duration,
            title: title,
            date: recordingDate
          )
          state = State() // Reset state
          return .merge(
            .send(.delegate(.recordingCompleted(result))),
            .run { _ in
              guard didSaveRecording else { return }
              await longRecordingAudioClient.markRecordingSaved(recordingUrl)
            },
            .run { [timestampedText] send in
              guard timestampedText == nil else { return }
              guard userDefaults.isTranscriptionEnabled() else { return }
              if let (text, segs) = await longRecordingAudioClient.recognizeAudio(recordingUrl) {
                let transcription = TimestampedTranscription(segments: segs, fullText: text)
                await send(.transcriptionCompleted(recordingId, transcription.toJSON()))
              }
            }
          )

        case .pauseResumeButtonTapped:
          if state.recordingState == .paused {
            state.recordingState = .recording
            let duration = state.duration
            return .run { send in
              await longRecordingAudioClient.resumeRecording()
              // 割り込み直後などで再開できなかった場合は一時停止の表示に戻す
              if case .paused = await longRecordingAudioClient.recordingState() {
                await send(.recorderPauseStateChanged(isPaused: true))
                return
              }
              await liveActivityClient.updateActivity(duration, false)
            }
          } else {
            state.recordingState = .paused
            let duration = state.duration
            return .run { _ in
              await longRecordingAudioClient.pauseRecording()
              await liveActivityClient.updateActivity(duration, true)
            }
          }

        case .onAppear:
          let preset = RecordingPreset(rawValue: userDefaults.selectedRecordingPreset()) ?? .memo
          state.selectedPreset = preset
          if preset != .custom {
            state.noiseCancellationEnabled = preset.noiseCancellationEnabled
            state.autoGainControlEnabled = preset.autoGainControlEnabled
          } else {
            state.noiseCancellationEnabled = userDefaults.noiseCancellationEnabled()
            state.autoGainControlEnabled = userDefaults.autoGainControlEnabled()
          }
          return .none

        case let .presetSelected(preset):
          state.selectedPreset = preset
          userDefaults.setSelectedRecordingPreset(preset.rawValue)
          if preset != .custom {
            state.noiseCancellationEnabled = preset.noiseCancellationEnabled
            state.autoGainControlEnabled = preset.autoGainControlEnabled
          }
          return .none

        case let .noiseCancellationToggled(enabled):
          state.noiseCancellationEnabled = enabled
          state.selectedPreset = .custom
          userDefaults.setNoiseCancellationEnabled(enabled)
          userDefaults.setSelectedRecordingPreset(RecordingPreset.custom.rawValue)
          return .none

        case let .autoGainControlToggled(enabled):
          state.autoGainControlEnabled = enabled
          state.selectedPreset = .custom
          userDefaults.setAutoGainControlEnabled(enabled)
          userDefaults.setSelectedRecordingPreset(RecordingPreset.custom.rawValue)
          return .none
        }

      case let .permissionResponse(granted):
        state.audioPermission = granted ? .granted : .denied
        if granted {
          state.recordingState = .recording
          state.recordingId = uuid() // 新しい録音IDを生成
          return .merge(
            .send(.delegate(.recordingWillStart)),
            startRecording(state: &state),
            .run { _ in
              await liveActivityClient.startActivity()
            }
          )
        }
        return .none

      case .audioRecorderDidFinish(.success(true)):
        return .none

      case .audioRecorderDidFinish(.success(false)):
        state.recordingState = .idle
        return .run { _ in await liveActivityClient.endActivity() }

      case .audioRecorderDidFinish(.failure):
        state.recordingState = .idle
        return .run { _ in await liveActivityClient.endActivity() }

      case let .timerUpdated(time):
        // Live Activity の時間表示はウィジェット側が開始時刻から数えるので、ここで毎秒更新しない。
        // 更新するのは開始・一時停止・再開のときだけ（#225）
        state.duration = time
        return .none

      case let .recorderPauseStateChanged(isPaused):
        // ボタン操作による一時停止/再開では既に同じ状態になっているので何もしない
        let duration = state.duration
        if isPaused, state.recordingState == .recording {
          state.recordingState = .paused
          return .run { _ in await liveActivityClient.updateActivity(duration, true) }
        }
        if !isPaused, state.recordingState == .paused {
          state.recordingState = .recording
          return .run { _ in await liveActivityClient.updateActivity(duration, false) }
        }
        return .none

      case let .volumesUpdated(volume):
        state.volumes = volume
        state.waveform.append(decibels: volume)
        return .none

      case let .resultTextUpdated(text):
        state.resultText = text
        return .none

      case let .waveFormHeightsUpdated(heights):
        state.waveFormHeights = heights
        return .none

      case let .transcriptionCompleted(id, json):
        // Update DB record with transcription result
        if let json = json {
          MainActor.assumeIsolated {
            if let voice = voiceMemoRepository.fetch(id) {
              let fullText = TimestampedTranscription.fromJSON(json)?.fullText ?? voice.resultText
              let updated = VoiceMemoRepositoryClient.VoiceMemoVoice(
                uuid: voice.uuid,
                date: voice.date,
                duration: voice.duration,
                title: voice.title,
                url: voice.url,
                text: fullText,
                timestampedText: json,
                fileFormat: voice.fileFormat,
                samplingFrequency: voice.samplingFrequency,
                quantizationBitDepth: voice.quantizationBitDepth,
                numberOfChannels: voice.numberOfChannels
              )
              voiceMemoRepository.update(updated)
            }
          }
        }
        return .none

      case .delegate:
        return .none
      }
    }
  }

  private func startRecording(state: inout State) -> Effect<Action> {
    // 録音開始時の設定をStateに保存
    let fileFormat = userDefaults.selectedFileFormat()
    let samplingFrequency = userDefaults.samplingFrequency()
    let bitDepth = userDefaults.quantizationBitDepth()
    let channels = userDefaults.numberOfChannels()

    state.recordingFileFormat = fileFormat
    state.recordingSamplingFrequency = samplingFrequency
    state.recordingBitDepth = bitDepth
    state.recordingChannels = channels

    let url = createRecordingURL(with: state.recordingId, fileFormat: fileFormat)
    let audioFileFormat: RecordingConfiguration.AudioFileFormat = fileFormat.uppercased() == "WAV" ? .wav : .m4a
    let configuration = RecordingConfiguration(
      fileFormat: audioFileFormat,
      quality: .high,
      sampleRate: samplingFrequency,
      numberOfChannels: channels,
      noiseCancellationEnabled: state.noiseCancellationEnabled,
      autoGainControlEnabled: state.autoGainControlEnabled
    )

    // 録音時間と波形を初期化
    state.duration = 0
    state.waveform.reset()

    return .run { send in
      async let recording: Void = send(
        .audioRecorderDidFinish(
          TaskResult { try await longRecordingAudioClient.startRecording(url, configuration) }
        )
      )

      async let timerUpdates: Void = {
        // 他アプリの録音や電話の割り込みでは、レコーダーが自分で一時停止/再開する。
        // その変化を画面に伝えないと「録音中」の表示のまま時間と波形だけが止まって見えるので、変化したときだけ通知する。
        // バックグラウンドでは画面に出す時間・音量・波形の更新が要らない。
        // 1秒ごとに一時停止の変化だけを見て、CPU の起床を減らす（#225）
        var wasRecording = true
        while !Task.isCancelled {
          let isForeground = await appForeground.isForeground()
          try? await clock.sleep(for: isForeground ? .milliseconds(100) : .seconds(1))
          guard !Task.isCancelled else { break }
          let state = await longRecordingAudioClient.recordingState()
          let isRecording: Bool
          switch state {
          case .recording: isRecording = true
          case .paused: isRecording = false
          default: continue
          }
          if isRecording != wasRecording {
            wasRecording = isRecording
            // Live Activity はこの時間から数え直すので、バックグラウンドでも最新の時間にしてから伝える
            await send(.timerUpdated(await longRecordingAudioClient.currentTime()))
            await send(.recorderPauseStateChanged(isPaused: !isRecording))
          }
          guard isRecording, isForeground else { continue }
          let currentTime = await longRecordingAudioClient.currentTime()
          let volume = await longRecordingAudioClient.audioLevel()
          await send(.timerUpdated(currentTime))
          await send(.volumesUpdated(volume))
        }
      }()

      _ = await (recording, timerUpdates)
    }
    .cancellable(id: CancelID.recording)
  }

  private func createRecordingURL(with id: UUID, fileFormat: String) -> URL {
    let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let fileExtension = fileFormat.uppercased() == "WAV" ? "wav" : "m4a"
    return documentsPath.appendingPathComponent("\(id.uuidString).\(fileExtension)")
  }
}

struct RecordingView: View {
  @SwiftUI.Bindable var store: StoreOf<RecordingFeature>
  @State private var ringProgress: CGFloat = 0.0
  @State private var showAudioSettings = false

  private func send(_ action: RecordingFeature.Action.View) {
    store.send(.view(action))
  }

  var body: some View {
    WithPerceptionTracking {
      NavigationStack {
        VStack(spacing: 24) {

          // Recording Status and Timer
          recordingStatusView
            .padding(.horizontal)

          // Audio Level Visualization（波形は画面の端から端まで使うので左右の余白を付けない）
          if store.recordingState == .recording || store.recordingState == .paused {
            audioVisualizationView
          }

          // Transcription Text
          if !store.resultText.isEmpty {
            transcriptionView
              .padding(.horizontal)
          }

          Spacer()

          // Control Buttons
          controlButtonsView
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle(String(localized: "録音", table: "Recording"))
        .navigationBarTitleDisplayMode(.large)
        .onAppear {
          send(.onAppear)
        }
        .alert(String(localized: "録音完了", table: "Recording"), isPresented: $store.showTitleDialog) {
          TextField(String(localized: "タイトル"), text: $store.tempTitle)
          Button(String(localized: "保存")) {
            send(.saveWithTitle)
          }
          Button(String(localized: "スキップ", table: "Recording"), role: .cancel) {
            send(.skipTitle)
          }
        } message: {
          Text(String(localized: "この録音にタイトルをつけますか？", table: "Recording"))
        }
      }
    }
  }

  private var presetSelectorView: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 12) {
        ForEach(RecordingPreset.allCases, id: \.self) { preset in
          Button {
            send(.presetSelected(preset))
          } label: {
            VStack(spacing: 4) {
              Text(preset.icon)
                .font(.title2)
              Text(preset.displayName)
                .font(.caption2)
                .fontWeight(store.selectedPreset == preset ? .bold : .regular)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(store.selectedPreset == preset ? Color.accentColor.opacity(0.15) : Color(.systemGray6))
            .foregroundColor(store.selectedPreset == preset ? .accentColor : .primary)
            .cornerRadius(12)
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .stroke(store.selectedPreset == preset ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
          }
        }
      }
      .padding(.horizontal)
    }
  }

  private var audioSettingsSheet: some View {
    NavigationStack {
      List {
        Section(String(localized: "プリセット", table: "Recording")) {
          ForEach(RecordingPreset.allCases, id: \.self) { preset in
            Button {
              send(.presetSelected(preset))
            } label: {
              HStack(spacing: 12) {
                Text(preset.icon)
                  .font(.title3)
                  .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                  Text(preset.displayName)
                    .foregroundColor(.primary)
                    .fontWeight(store.selectedPreset == preset ? .semibold : .regular)
                  Text(preset.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                }
                Spacer()
                if store.selectedPreset == preset {
                  Image(systemName: "checkmark")
                    .foregroundColor(.accentColor)
                    .fontWeight(.semibold)
                }
              }
            }
          }
        }

        Section(String(localized: "詳細")) {
          HStack {
            Text(String(localized: "フォーマット", table: "Recording"))
            Spacer()
            Text(store.selectedPreset.fileFormat.uppercased())
              .foregroundColor(.secondary)
          }

          HStack {
            Text(String(localized: "サンプルレート", table: "Recording"))
            Spacer()
            Text(store.selectedPreset.sampleRate >= 1000
              ? String(format: "%.0f kHz", store.selectedPreset.sampleRate / 1000)
              : String(format: "%.0f Hz", store.selectedPreset.sampleRate))
              .foregroundColor(.secondary)
          }
        }

        Section {
          Toggle(String(localized: "ノイズキャンセリング", table: "Recording"), isOn: Binding(
            get: { store.noiseCancellationEnabled },
            set: { send(.noiseCancellationToggled($0)) }
          ))
          .disabled(store.selectedPreset != .custom)

          Toggle(String(localized: "音量の自動調整", table: "Recording"), isOn: Binding(
            get: { store.autoGainControlEnabled },
            set: { send(.autoGainControlToggled($0)) }
          ))
          .disabled(store.selectedPreset != .custom)
        } footer: {
          if store.selectedPreset != .custom {
            Text(String(localized: "トグルを変更するには「カスタム」を選択してください", table: "Recording"))
          }
        }
      }
      .navigationTitle(store.selectedPreset.settingsTitle)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button(String(localized: "完了")) { showAudioSettings = false }
        }
      }
    }
  }

  private var recordingStatusView: some View {
    VStack(spacing: 16) {
      VStack(spacing: 8) {
        // Recording Status Text
        Text(recordingStatusText)
          .font(.title2)
          .fontWeight(.bold)
          .foregroundColor(recordingStatusColor)
          .animation(.easeInOut(duration: 1), value: store.duration)

        // Duration
        if let formattedDuration = dateComponentsFormatter.string(from: store.duration) {
          Text(formattedDuration)
            .font(.title.monospacedDigit())
            .fontWeight(.bold)
        }
      }
    }
  }

  private var audioVisualizationView: some View {
    RecordingWaveformView(
      samples: store.waveform.samples,
      duration: store.duration,
      isRecording: store.recordingState == .recording
    )
      .frame(height: 220)
      .padding(.vertical, 8)
  }

  private var transcriptionView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(String(localized: "音声認識結果", table: "Recording"))
        .font(.headline)
        .foregroundColor(.secondary)

      ScrollView {
        Text(store.resultText)
          .font(.body)
          .padding()
          .background(Color(.systemGray6))
          .cornerRadius(12)
      }
      .frame(maxHeight: 120)
    }
    .padding(.horizontal)
  }

  private var controlButtonsView: some View {
    HStack(spacing: 32) {
      if store.recordingState == .idle {
        recordButton
          .overlay(alignment: .trailing) {
            Button {
              showAudioSettings = true
            } label: {
              Image(systemName: "gearshape")
                .font(.title2)
                .foregroundColor(.secondary)
                .frame(width: 44, height: 44)
                .background(Color(.systemGray6))
                .clipShape(Circle())
            }
            .sheet(isPresented: $showAudioSettings) {
              audioSettingsSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .offset(x: 64)
          }
          .frame(maxWidth: .infinity)
      } else {
        // Stop Button
        stopButton

        // Pause/Resume Button
        pauseResumeButton
      }
    }
  }

  private var recordButton: some View {
    Button {
      send(.recordButtonTapped)
    } label: {
      ZStack {
        Circle()
          .fill(Color.red)
          .frame(width: 80, height: 80)

        Circle()
          .fill(Color.white)
          .frame(width: 30, height: 30)
      }
    }
    .disabled(store.audioPermission == .denied)
    .opacity(store.audioPermission == .denied ? 0.3 : 1.0)
  }

  private var stopButton: some View {
    Button {
      send(.stopButtonTapped)
    } label: {
      ZStack {
        Circle()
          .fill(Color(.systemGray))
          .frame(width: 70, height: 70)

        RoundedRectangle(cornerRadius: 4)
          .fill(Color.red)
          .frame(width: 25, height: 25)
      }
    }
  }

  private var pauseResumeButton: some View {
    Button {
      send(.pauseResumeButtonTapped)
    } label: {
      ZStack {
        Circle()
          .fill(Color(.systemGray2))
          .frame(width: 60, height: 60)

        Image(systemName: store.recordingState == .paused ? "play.fill" : "pause.fill")
          .font(.title2)
          .foregroundColor(.white)
      }
    }
  }

  private var recordingStatusText: String {
    switch store.recordingState {
    case .idle:
      return String(localized: "録音準備完了", table: "Recording")
    case .recording:
      return String(localized: "録音中", table: "Recording")
    case .paused:
      return String(localized: "一時停止中", table: "Recording")
    case .encoding:
      return String(localized: "保存中...", table: "Recording")
    }
  }

  private var recordingStatusColor: Color {
    switch store.recordingState {
    case .idle:
      return .primary
    case .recording:
      return .red
    case .paused:
      return .orange
    case .encoding:
      return .blue
    }
  }
}

#Preview {
  RecordingView(
    store: Store(initialState: RecordingFeature.State()) {
      RecordingFeature()
    }
  )
}
