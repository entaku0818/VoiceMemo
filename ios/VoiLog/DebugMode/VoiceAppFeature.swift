import SwiftUI
import ComposableArchitecture
import os.log
import StoreKit

// MARK: - Main App Feature
@Reducer
struct VoiceAppFeature {
  enum SyncStatus: Equatable {
    case idle
    case syncing
    case synced
    case error
  }

  @ObservableState
  struct State: Equatable {
    var recordingFeature = RecordingFeature.State()
    var playbackFeature = PlaybackFeature.State()
    var playlistFeature = PlaylistListFeature.State()
    var settingFeature = SettingReducer.State(
      selectedFileFormat: "WAV",
      samplingFrequency: 44100.0,
      quantizationBitDepth: 16,
      numberOfChannels: 2,
      microphonesVolume: 75.0,
      developerSupported: false,
      hasPurchasedPremium: false
    )
    var selectedTab: Int = 0  // 0=録音, 1=再生, 2=プレイリスト, 3=設定

    // Cloud sync state
    var isSyncing = false
    var syncStatus: SyncStatus = .idle
    var syncError: String?
    var showSyncError = false

    // Tutorial state
    var tutorialFeature = TutorialFeature.State()
    var shouldShowTutorial = false

    // Paywall state
    var showPaywall = false
    /// ペイウォールを開いたきっかけ。paywall_* イベントの source パラメータになる
    var paywallSource = PaywallSource.featureGate

    // Recording lock alert
    var showRecordingLockAlert = false
    var queuedReviewMemoID: UUID?

    // First recording celebration
    var showFirstRecordingCelebration = false

    // Trial promotion (shown at 10th recording)
    var showTrialPromotion = false
  }

  enum Action: BindableAction {
    case binding(BindingAction<State>)
    case view(View)
    case recordingFeature(RecordingFeature.Action)
    case playbackFeature(PlaybackFeature.Action)
    case playlistFeature(PlaylistListFeature.Action)
    case settingFeature(SettingReducer.Action)
    case tutorialFeature(TutorialFeature.Action)

    enum View {
      case onAppear
      case refreshPremiumStatus
      case openReviewReminder(UUID)
      case syncToCloud
      case checkSyncStatus
      case dismissSyncError
      case startTutorial
      case dismissPaywall
      case dismissFirstRecordingCelebration
      case dismissTrialPromotion
      case startTrialFromPromotion
    }

    // Internal actions
    case syncCompleted(Result<Bool, Error>)
    case syncStatusChecked(hasDifferences: Bool)
    case resetSyncStatus
    case premiumStatusRefreshed(Bool?)
  }

  @Dependency(\.voiceMemoRepository) var voiceMemoRepository
  @Dependency(\.userDefaults) var userDefaultsClient
  @Dependency(\.voiceMemoCoredataAccessor) var coreDataAccessor
  @Dependency(\.appTracking) var appTracking
  @Dependency(\.interruptedRecordingRecovery) var interruptedRecordingRecovery
  @Dependency(\.date.now) var now
  @Dependency(\.firebaseAnalytics) var analytics
  @Dependency(\.purchaseManager) var purchaseManager
  @Dependency(\.reviewReminder) var reviewReminder

  var body: some Reducer<State, Action> {
    BindingReducer()

    Scope(state: \.recordingFeature, action: \.recordingFeature) {
      RecordingFeature()
    }

    Scope(state: \.playbackFeature, action: \.playbackFeature) {
      PlaybackFeature()
    }

    Scope(state: \.playlistFeature, action: \.playlistFeature) {
      PlaylistListFeature()
    }

    Scope(state: \.settingFeature, action: \.settingFeature) {
      SettingReducer()
    }

    Scope(state: \.tutorialFeature, action: \.tutorialFeature) {
      TutorialFeature()
    }

    Reduce { state, action in
      switch action {
      case .binding(\.selectedTab):
        // 録音中は他タブへの移動を禁止
        let isRecording = state.recordingFeature.recordingState == .recording
          || state.recordingFeature.recordingState == .paused
          || state.recordingFeature.recordingState == .encoding
        if isRecording && state.selectedTab != 0 {
          state.selectedTab = 0  // 録音タブに戻す
          state.showRecordingLockAlert = true
        }
        return .none

      case .binding:
        return .none

      case let .view(viewAction):
        switch viewAction {
        case let .openReviewReminder(id):
          if state.recordingFeature.recordingState == .recording || state.recordingFeature.recordingState == .paused || state.recordingFeature.recordingState == .encoding {
            if state.queuedReviewMemoID != id { analytics.recordGrowth(.reminderOpened(.deferred)) }
            state.queuedReviewMemoID = id
            state.showRecordingLockAlert = true
            return .none
          }
          state.queuedReviewMemoID = nil
          state.selectedTab = 1
          return .send(.playbackFeature(.view(.openReview(id))))

        case .onAppear:
          // 課金状態を更新
          let hasPurchased = userDefaultsClient.hasPurchasedProduct()
          updatePremiumStatus(state: &state, isPremium: hasPurchased)

          // 初回起動時のチュートリアル表示判定
          let isFirstLaunch = !userDefaultsClient.bool(UserDefaultsKeys.firstLaunch)
          let tutorialCompleted = userDefaultsClient.bool(UserDefaultsKeys.tutorialCompleted)

          if isFirstLaunch {
            userDefaultsClient.set(true, UserDefaultsKeys.firstLaunch)
          }

          // 月1課金案内（issue #228）。初回起動と、App Open 広告が出る起動回には出さない
          if userDefaultsClient.date(UserDefaultsKeys.monthlyPaywallFirstSeenAt) == nil {
            userDefaultsClient.setDate(now, UserDefaultsKeys.monthlyPaywallFirstSeenAt)
          }
          let isAppOpenAdLaunch = MonthlyPaywallPolicy.isAppOpenAdLaunch(
            appUsageCount: UserDefaults.standard.integer(forKey: "appUsageCount"),
            displayInterval: AppOpenAdManager.defaultDisplayInterval
          )
          presentMonthlyPaywallIfNeeded(
            state: &state,
            trigger: .launch,
            hasCompetingPrompt: isFirstLaunch || isAppOpenAdLaunch
          )

          // 重複データを削除（バックグラウンドで実行）
          let cleanupEffect: Effect<Action> = .run { _ in
            await MainActor.run {
              let removedCount = coreDataAccessor.removeDuplicates()
              if removedCount > 0 {
                AppLogger.data.info("Cleaned up \(removedCount) duplicate records on startup")
              }
            }
          }

          // 前回、録音中にアプリが終了していたら、その録音を一覧へ戻す（#223）
          let recoveryEffect: Effect<Action> = .run { send in
            let ids = await interruptedRecordingRecovery.recover()
            guard !ids.isEmpty else { return }
            let restored = await voiceMemoRepository.restoreInterruptedRecordings(Set(ids))
            if restored > 0 {
              await send(.playbackFeature(.view(.reloadData)))
            }
          }

          if isFirstLaunch && !tutorialCompleted {
            state.shouldShowTutorial = true
            // ATTプロンプトはチュートリアル完了後まで遅らせる（ダイアログを重ねない）
            return .merge(
              cleanupEffect,
              recoveryEffect,
              .send(.tutorialFeature(.view(.start)))
            )
          }

          return .merge(
            cleanupEffect,
            recoveryEffect,
            requestAppTrackingAuthorizationEffect()
          )

        case .refreshPremiumStatus:
          return .run { send in
            await send(.premiumStatusRefreshed(await purchaseManager.refreshPremiumStatus()))
          }

        case .startTutorial:
          state.shouldShowTutorial = true
          return .send(.tutorialFeature(.view(.start)))

        case .syncToCloud:
          // 課金チェック
          guard state.settingFeature.hasPurchasedPremium else {
            state.paywallSource = .cloudSync
            state.showPaywall = true
            return .none
          }

          guard !state.isSyncing else { return .none }
          state.isSyncing = true
          state.syncStatus = .syncing
          state.syncError = nil

          return .run { send in
            do {
              let success = await voiceMemoRepository.syncToCloud()
              await send(.syncCompleted(.success(success)))
            } catch {
              await send(.syncCompleted(.failure(error)))
            }
          }

        case .checkSyncStatus:
          // 既に同期中の場合はスキップ
          let currentStatus = state.syncStatus
          AppLogger.sync.debug("checkSyncStatus called, current status: \(String(describing: currentStatus))")
          guard currentStatus != .syncing else {
            AppLogger.sync.debug("Skipping - already syncing")
            return .none
          }

          return .run { send in
            AppLogger.sync.debug("Checking for differences...")
            let hasDifferences = await voiceMemoRepository.checkForDifferences()
            AppLogger.sync.debug("hasDifferences: \(hasDifferences)")
            await send(.syncStatusChecked(hasDifferences: hasDifferences))
          }

        case .dismissSyncError:
          state.showSyncError = false
          state.syncError = nil
          state.syncStatus = .idle
          return .none

        case .dismissPaywall:
          state.showPaywall = false
          state.paywallSource = .featureGate
          // 購入状態を更新
          updatePremiumStatus(state: &state, isPremium: userDefaultsClient.hasPurchasedProduct())
          return .none

        case .dismissFirstRecordingCelebration:
          state.showFirstRecordingCelebration = false
          return .none

        case .dismissTrialPromotion:
          state.showTrialPromotion = false
          return .none

        case .startTrialFromPromotion:
          state.showTrialPromotion = false
          state.paywallSource = .trialPromotion
          state.showPaywall = true
          return .none
        }

      case .recordingFeature(.delegate(.recordingWillStart)):
        state.playbackFeature.justSavedMemoID = nil
        // 録音開始時に再生中の音声を停止
        if state.playbackFeature.playbackState == .playing {
          return .send(.playbackFeature(.view(.stopButtonTapped)))
        }
        // チュートリアルの tryRecording ステップ中はオーバーレイを非表示
        if state.shouldShowTutorial && state.tutorialFeature.currentStep == .tryRecording {
          state.shouldShowTutorial = false
        }
        return .none

      case let .recordingFeature(.delegate(.recordingCompleted(result))):
        state.playbackFeature.justSavedMemoID = result.savedMemoID
        let pendingReview = state.queuedReviewMemoID
        state.queuedReviewMemoID = nil
        let pendingReviewEffect: Effect<Action> = pendingReview.map { .send(.view(.openReviewReminder($0))) } ?? .none
        // 録音完了時に再生タブに自動切り替え
        state.selectedTab = 1

        // チュートリアルの tryRecording ステップ中なら自動完了
        if state.tutorialFeature.currentStep == .tryRecording {
          state.shouldShowTutorial = false
          return .merge(
            pendingReviewEffect,
            .send(.tutorialFeature(.view(.complete))),
            .send(.playbackFeature(.view(.reloadData))),
            .run { _ in reviewReminder.cancelRecordingPrompts() }
          )
        }

        // 初回録音判定 → 祝福モーダル + 通知キャンセル
        let isFirstRecording = !userDefaultsClient.bool(UserDefaultsKeys.firstRecordingCompleted)
        if isFirstRecording {
          userDefaultsClient.set(true, UserDefaultsKeys.firstRecordingCompleted)
          state.showFirstRecordingCelebration = true
        }

        // 録音回数をインクリメントしてレビューリクエスト判定（Apple側で年3回まで自動制限）
        //
        // 以前はここが起動回数と同じ "appUsageCount" を加算していた。そのため
        // 録音のたびにカウンタが進み、App Open 広告の「起動5回に1回」ゲート
        // (AppOpenAdManager.showAdIfNeeded) が5の倍数を跨いで空振りしていた。
        // 逆に「10回録音でトライアル訴求」も起動回数で水増しされ早く出ていた。
        let recordingCount = UserDefaults.standard.integer(forKey: UserDefaultsKeys.recordingCompletedCount) + 1
        UserDefaults.standard.set(recordingCount, forKey: UserDefaultsKeys.recordingCompletedCount)

        // 10回録音達成トライアル訴求（非プレミアム・未表示のみ）
        if recordingCount == 10
            && !state.settingFeature.hasPurchasedPremium
            && !userDefaultsClient.bool(UserDefaultsKeys.trialPromotionShown) {
          userDefaultsClient.set(true, UserDefaultsKeys.trialPromotionShown)
          state.showTrialPromotion = true
          // 自動の課金案内として数え、直後に月1案内を重ねない
          userDefaultsClient.setDate(now, UserDefaultsKeys.autoPaywallLastShownAt)
        }

        // 月1課金案内（issue #228）。お祝い・トライアル訴求と同時には出さない
        let didShowMonthlyPaywall = presentMonthlyPaywallIfNeeded(
          state: &state,
          trigger: .afterRecording,
          hasCompetingPrompt: isFirstRecording || state.showTrialPromotion
        )

        // ペイウォールを出した回はレビュー依頼を重ねない
        let reviewEffect: Effect<Action> = recordingCount >= 2 && !didShowMonthlyPaywall ? .run { _ in
          try? await Task.sleep(nanoseconds: 2_000_000_000)
          await MainActor.run {
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene {
              SKStoreReviewController.requestReview(in: windowScene)
            }
          }
        } : .none

        return .merge(
          .send(.playbackFeature(.view(.reloadData))),
          reviewEffect,
          pendingReviewEffect,
          .run { [isFirstRecording] _ in
            if isFirstRecording {
              reviewReminder.cancelRecordingPrompts()
            }
          }
        )

      case .recordingFeature:
        return .none

      case .playbackFeature(.view(.onAppear)):
        // 課金ユーザーのみ同期状態をチェック
        guard state.settingFeature.hasPurchasedPremium else {
          return .none
        }
        AppLogger.sync.debug("PlaybackView onAppear - checking sync status")
        return .send(.view(.checkSyncStatus))

      case let .playbackFeature(.delegate(.showTranscriptionPaywall(reason))):
        state.paywallSource = reason == .freeLimitReached ? .transcriptionLimit : .transcriptionAdSkipped
        state.showPaywall = true
        return .none

      case .playbackFeature(.delegate(.showPaywall)):
        state.paywallSource = .audioEditor
        state.showPaywall = true
        return .none

      case .playbackFeature:
        return .none

      case .playlistFeature:
        return .none

      case .settingFeature(.delegate(.startTutorialRequested)):
        state.shouldShowTutorial = true
        return .send(.tutorialFeature(.view(.start)))

      case .settingFeature(.delegate(.recordingsRestored)):
        // 復元した録音を一覧へ反映する
        return .send(.playbackFeature(.view(.reloadData)))

      case .settingFeature(.restoreResponse(true)):
        updatePremiumStatus(state: &state, isPremium: userDefaultsClient.hasPurchasedProduct())
        return .none

      case .settingFeature:
        return .none

      case .tutorialFeature(.delegate(.tutorialCompleted)):
        state.shouldShowTutorial = false
        // 初回起動でチュートリアルを見せた場合、onAppearでは出していないのでここで出す
        return requestAppTrackingAuthorizationEffect()

      case .tutorialFeature(.delegate(.switchToTab(let tabIndex))):
        state.selectedTab = tabIndex
        return .none

      case .tutorialFeature:
        return .none

      case let .syncCompleted(result):
        state.isSyncing = false
        switch result {
        case .success(let success):
          if !success {
            state.syncError = String(localized: "一部のファイルの同期に失敗しました")
            state.showSyncError = true
            state.syncStatus = .error
          } else {
            state.syncStatus = .synced
          }
          // Reload data after sync (同期完了表示は維持)
          return .send(.playbackFeature(.view(.reloadData)))
        case .failure(let error):
          state.syncError = error.localizedDescription
          state.showSyncError = true
          state.syncStatus = .error
          return .none
        }

      case let .syncStatusChecked(hasDifferences):
        AppLogger.sync.debug("syncStatusChecked - hasDifferences: \(hasDifferences)")
        if hasDifferences {
          // 差分がある場合はidleのまま（同期ボタン押下を促す）
          state.syncStatus = .idle
          AppLogger.sync.debug("Status set to: idle (has differences)")
        } else {
          // 差分がない場合は同期完了表示（維持）
          state.syncStatus = .synced
          AppLogger.sync.debug("Status set to: synced (no differences)")
        }
        return .none

      case .resetSyncStatus:
        state.syncStatus = .idle
        return .none

      case let .premiumStatusRefreshed(isPremium):
        if let isPremium {
          updatePremiumStatus(state: &state, isPremium: isPremium)
        }
        return .none
      }
    }
  }

  private func updatePremiumStatus(state: inout State, isPremium: Bool) {
    state.settingFeature.hasPurchasedPremium = isPremium
    state.playbackFeature.hasPurchasedPremium = isPremium
    state.playlistFeature.hasPurchasedPremium = isPremium
    guard isPremium else { return }

    // A refresh can finish after startup has already presented an upgrade offer.
    state.showPaywall = false
    state.showTrialPromotion = false
    state.playbackFeature.showPaywall = false
    state.playbackFeature.showTranscriptionPremiumPrompt = false
    state.playbackFeature.showRewardedAdConfirmation = false
    state.playlistFeature.isShowingPaywall = false
  }

  /// 月1課金案内（issue #228）を出す条件を満たしていれば、ペイウォールを出す。出したら true。
  @discardableResult
  private func presentMonthlyPaywallIfNeeded(
    state: inout State,
    trigger: MonthlyPaywallPolicy.Trigger,
    hasCompetingPrompt: Bool
  ) -> Bool {
    let isBusy = state.recordingFeature.recordingState != .idle
      || state.playbackFeature.playbackState == .playing
    // 出さないことが確定している場合は時計を読まない（date 依存を持たない既存テストを壊さないため）
    guard !state.showPaywall,
          !state.settingFeature.hasPurchasedPremium,
          !isBusy,
          !hasCompetingPrompt,
          let firstSeenAt = userDefaultsClient.date(UserDefaultsKeys.monthlyPaywallFirstSeenAt) else {
      return false
    }
    let now = self.now
    guard MonthlyPaywallPolicy.shouldShow(
            now: now,
            isPremium: false,
            firstSeenAt: firstSeenAt,
            lastShownAt: userDefaultsClient.date(UserDefaultsKeys.autoPaywallLastShownAt),
            isBusy: false,
            hasCompetingPrompt: false
          ) else {
      return false
    }
    userDefaultsClient.setDate(now, UserDefaultsKeys.autoPaywallLastShownAt)
    state.paywallSource = trigger == .launch ? .monthlyLaunch : .monthlyAfterRecording
    state.showPaywall = true
    analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.monthlyPaywallShown, [
      "trigger": trigger.rawValue
    ])
    return true
  }

  /// ATTの許諾プロンプトを表示する effect。
  /// 未決定のときだけプロンプトが出る（決定済みなら client 側で早期リターンする）。
  /// 課金ユーザーにも呼ぶ：ATTはFirebase Analytics等の計測にも影響し、広告専用の許諾ではないため。
  private func requestAppTrackingAuthorizationEffect() -> Effect<Action> {
    .run { _ in
      _ = await appTracking.requestAuthorization()
    }
  }
}

struct VoiceAppView: View {
  @SwiftUI.Bindable var store: StoreOf<VoiceAppFeature>
  let recordAdmobUnitId: String
  let playListAdmobUnitId: String
  let admobUnitId: String

  var body: some View {
    TabView(selection: $store.selectedTab) {
      // 録音タブ
      NavigationStack {
        VStack(spacing: 0) {
          RecordingView(
            store: store.scope(state: \.recordingFeature, action: \.recordingFeature)
          )

          if !store.settingFeature.hasPurchasedPremium {
            AdmobBannerView(unitId: recordAdmobUnitId)
              .frame(height: AdmobBannerView.adaptiveHeight)
          }
        }
      }
      .tabItem {
        Image(systemName: "record.circle")
        Text(String(localized: "録音"))
      }
      .tag(0)

      // 再生タブ
      NavigationStack {
        VStack(spacing: 0) {
          PlaybackView(
            store: store.scope(state: \.playbackFeature, action: \.playbackFeature),
            detailBannerFallbackUnitId: recordAdmobUnitId
          )

          if !store.settingFeature.hasPurchasedPremium {
            AdmobBannerView(unitId: recordAdmobUnitId)
              .frame(height: AdmobBannerView.adaptiveHeight)
          }
        }
        .toolbar {
          ToolbarItem(placement: .navigationBarTrailing) {
            SyncStatusView(
              syncStatus: store.syncStatus
            ) { store.send(.view(.syncToCloud)) }
          }
        }
      }
      .tabItem {
        Image(systemName: "play.circle")
        Text(String(localized: "再生"))
      }
      .tag(1)

      // プレイリストタブ
      NavigationStack {
        VStack(spacing: 0) {
          ModernPlaylistListView(
            store: store.scope(state: \.playlistFeature, action: \.playlistFeature)
          )

          if !store.settingFeature.hasPurchasedPremium {
            AdmobBannerView(unitId: playListAdmobUnitId)
              .frame(height: AdmobBannerView.adaptiveHeight)
          }
        }
      }
      .tabItem {
        Image(systemName: "list.bullet")
        Text(String(localized: "プレイリスト"))
      }
      .tag(2)

      // 設定タブ
      NavigationStack {
        SettingView(
          store: store.scope(state: \.settingFeature, action: \.settingFeature),
          admobUnitId: admobUnitId
        )
        .navigationTitle(String(localized: "設定"))
      }
      .tabItem {
        Image(systemName: "gearshape")
        Text(String(localized: "設定"))
      }
      .tag(3)
    }
    .onAppear {
      store.send(.view(.onAppear))
      if let id = ReviewReminderNavigation.takePendingMemoID() {
        store.send(.view(.openReviewReminder(id)))
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .reviewReminderOpened)) { _ in
      if let id = ReviewReminderNavigation.takePendingMemoID() {
        store.send(.view(.openReviewReminder(id)))
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
      store.send(.view(.refreshPremiumStatus))
    }
    .alert(String(localized: "同期エラー"), isPresented: $store.showSyncError) {
      Button("OK") {
        store.send(.view(.dismissSyncError))
      }
    } message: {
      Text(store.syncError ?? String(localized: "同期中にエラーが発生しました"))
    }
    .alert(String(localized: "録音中"), isPresented: $store.showRecordingLockAlert) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(String(localized: "録音中は他の操作ができません"))
    }
    .overlay {
      // チュートリアルオーバーレイ
      if store.shouldShowTutorial && store.tutorialFeature.isActive {
        TutorialOverlayView(
          store: store.scope(state: \.tutorialFeature, action: \.tutorialFeature)
        )
      }
    }
    .fullScreenCover(isPresented: $store.showPaywall) {
      PaywallView(
        purchaseManager: PurchaseManager.shared,
        showsCloseButton: true,
        source: store.paywallSource.rawValue
      )
        .onDisappear {
          store.send(.view(.dismissPaywall))
        }
    }
    .sheet(isPresented: $store.showFirstRecordingCelebration) {
      FirstRecordingCelebrationView(
        onShare: {
          store.send(.view(.dismissFirstRecordingCelebration))
        },
        onEditTitle: {
          store.send(.view(.dismissFirstRecordingCelebration))
        },
        onRecordAgain: {
          store.send(.view(.dismissFirstRecordingCelebration))
          store.send(.binding(.set(\.selectedTab, 0)))
        },
        onDismiss: {
          store.send(.view(.dismissFirstRecordingCelebration))
        }
      )
    }
    .sheet(isPresented: $store.showTrialPromotion) {
      TrialPromotionView(
        onStartTrial: {
          store.send(.view(.startTrialFromPromotion))
        },
        onDismiss: {
          store.send(.view(.dismissTrialPromotion))
        }
      )
    }
  }
}

// MARK: - App Entry Point
struct VoiceAppEntryView: View {
  let recordAdmobUnitId: String
  let playListAdmobUnitId: String
  let admobUnitId: String

  var body: some View {
    VoiceAppView(
      store: Store(initialState: VoiceAppFeature.State()) {
        VoiceAppFeature()
      },
      recordAdmobUnitId: recordAdmobUnitId,
      playListAdmobUnitId: playListAdmobUnitId,
      admobUnitId: admobUnitId
    )
  }
}

// MARK: - Sync Status View
struct SyncStatusView: View {
  let syncStatus: VoiceAppFeature.SyncStatus
  let onSync: () -> Void

  var body: some View {
    switch syncStatus {
    case .idle:
      Button(action: onSync) {
        HStack(spacing: 4) {
          Image(systemName: "icloud.and.arrow.up")
          Text(String(localized: "同期"))
        }
        .font(.caption)
      }

    case .syncing:
      HStack(spacing: 4) {
        ProgressView()
          .controlSize(.mini)
        Text(String(localized: "同期中"))
          .font(.caption)
          .foregroundColor(.secondary)
      }

    case .synced:
      HStack(spacing: 4) {
        Image(systemName: "checkmark.icloud")
          .foregroundColor(.green)
        Text(String(localized: "同期完了"))
          .font(.caption)
          .foregroundColor(.green)
      }

    case .error:
      HStack(spacing: 4) {
        Image(systemName: "exclamationmark.icloud")
          .foregroundColor(.red)
        Text(String(localized: "エラー"))
          .font(.caption)
          .foregroundColor(.red)
      }
    }
  }
}

#Preview {
  VoiceAppView(
    store: Store(initialState: VoiceAppFeature.State()) {
      VoiceAppFeature()
    },
    recordAdmobUnitId: "ca-app-pub-3940256099942544/2934735716",
    playListAdmobUnitId: "ca-app-pub-3940256099942544/2934735716",
    admobUnitId: "ca-app-pub-3940256099942544/2934735716"
  )
}
