//
//  VoiceMemoApp.swift
//  VoiceMemo
//
//  Created by 遠藤拓弥 on 3.9.2022.
//

import SwiftUI
import ComposableArchitecture
import FirebaseCore
import GoogleMobileAds
import FirebaseCrashlytics
import RevenueCat
import UIKit
import Firebase
import UserNotifications
import BackgroundTasks
import ActivityKit
import os.log

class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @Dependency(\.userDefaults) var userDefaults

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if DEBUG
        if GrowthReviewUITestFixture.isEnabled {
            if ProcessInfo.processInfo.arguments.contains("--growth-analytics-sdk-probe"), FirebaseApp.app() == nil {
                FirebaseApp.configure()
            }
            return true
        }
        if AIConsentUITestFixture.isEnabled || AppIconUITestFixture.isEnabled { return true }
        #endif
        PaywallTiming.launch()
        // アプリ起動回数をインクリメント
        let appUsageCount = UserDefaults.standard.integer(forKey: "appUsageCount") + 1
        UserDefaults.standard.set(appUsageCount, forKey: "appUsageCount")

        // Firebase初期化（必須、同期）
        FirebaseApp.configure()
        Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(true)

        // ライブアクティビティのボタン操作（一時停止/再開/停止）を受け取る
        RecordingControlSignalObserver.shared.startObserving()

        // ロック画面/コントロールセンターからの再生操作を受け取る
        NowPlayingCommandCenter.shared.configure()

        // Install the delegate before permission callbacks so cold-launch notification taps are handled.
        UNUserNotificationCenter.current().delegate = self

        // 通知許可リクエストを遅延
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound, .badge]) { granted, _ in
                if granted {
                    DispatchQueue.main.async {
                        UNUserNotificationCenter.current().delegate = self
                    }
                    // 初回インストール時のみ D1/D3 リテンション通知をスケジュール
                    if self.userDefaults.installDate() == nil {
                        self.userDefaults.setInstallDate(Date())
                        NotificationScheduler.shared.scheduleD1Notification()
                        NotificationScheduler.shared.scheduleD3Notification()
                    }
                }
            }
        }

        return true
    }

    // UNUserNotificationCenterDelegate method
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        ReviewReminderNavigation.receive(userInfo: response.notification.request.content.userInfo)
        completionHandler()
    }
}

@main
struct VoiceMemoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var showSplash = true
    @Dependency(\.userDefaults) var userDefaults

    var admobUnitId: String!
    var recordAdmobUnitId: String!
    var playListAdmobUnitId: String!

    private let backgroundTaskManager = BackgroundTaskManager()

    /// ユニットテスト（XCTest）実行中かどうか。
    /// テストホストは VoiLog.app 本体のため、テスト時にアプリ UI を描画すると
    /// `@Perception.Bindable` を使うビューが `WithPerceptionTracking` 外で
    /// 評価され、`PerceptionRegistrar` 警告が非同期テストに紐づいて間欠失敗する (#147)。
    /// テスト時は UI を描画しないことでこのフレークを防ぐ。
    private var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    init() {
        let environmentConfig = loadEnvironmentVariables()
        self.admobUnitId = environmentConfig.admobKey
        self.recordAdmobUnitId = environmentConfig.recordAdmobKey
        self.playListAdmobUnitId = environmentConfig.playListAdmobKey

        #if DEBUG
        if GrowthReviewUITestFixture.isEnabled,
           ProcessInfo.processInfo.arguments.contains("--growth-analytics-sdk-probe"), FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        if AIConsentUITestFixture.isEnabled || AppIconUITestFixture.isEnabled || GrowthReviewUITestFixture.isEnabled { return }
        #endif
        // 画面から Purchases.shared が参照される前に初期化を完了させる。
        // 遅延すると起動直後のプラン・トライアル取得が SDK のアサーションで落ちる。
        Self.configurePurchasesBeforeUI(apiKey: environmentConfig.revenueCatKey)

        // データ読み込みも遅延（UIが先に表示されるようにする）
        // 注: VoiceAppFeature内でreloadDataが呼ばれるので、ここでの読み込みは不要
    }

    static func configurePurchasesBeforeUI(
        apiKey: String,
        configure: (String) -> Void = { Purchases.configure(withAPIKey: $0) }
    ) {
        configure(apiKey)
    }

    private var isAppIconUITest: Bool {
        #if DEBUG
        AppIconUITestFixture.isEnabled
        #else
        false
        #endif
    }

    @ViewBuilder private var appIconUITestView: some View {
        #if DEBUG
        AppIconUITestFixture.makeView()
        #endif
    }

    private var isConsentUITest: Bool {
        #if DEBUG
        AIConsentUITestFixture.isEnabled
        #else
        false
        #endif
    }

    @ViewBuilder
    private var consentUITestView: some View {
        #if DEBUG
        AIConsentUITestFixture.makeView()
        #endif
    }

    private var isGrowthReviewUITest: Bool {
        #if DEBUG
        GrowthReviewUITestFixture.isEnabled
        #else
        false
        #endif
    }

    @ViewBuilder private var growthReviewUITestView: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--paywall-preview") {
            PaywallView(purchaseManager: MockPurchaseManager.comparisonPreview(),
                        showsCloseButton: true, source: "preview")
                .allowsHitTesting(false)
        } else {
            GrowthReviewUITestFixture.makeView()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if isGrowthReviewUITest {
                growthReviewUITestView
            } else if isAppIconUITest {
                appIconUITestView
            } else if isConsentUITest {
                consentUITestView
            } else if isRunningUnitTests {
                // ユニットテスト時はアプリ UI を描画しない（#147 のフレーク対策）
                EmptyView()
            } else if showSplash {
                SplashView {
                    withAnimation {
                        showSplash = false
                    }
                }
            } else {
                VoiceAppView(
                    store: AppEnvironment.store,
                    recordAdmobUnitId: recordAdmobUnitId,
                    playListAdmobUnitId: playListAdmobUnitId,
                    admobUnitId: admobUnitId
                )
                .task { await TrialAttribution.reconcile() }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                    AppLogger.general.debug("Application did enter background")
                    backgroundTaskManager.registerBackgroundTask()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    AppLogger.general.debug("Application will enter foreground")
                    Task { await TrialAttribution.reconcile() }
                    backgroundTaskManager.endBackgroundTask()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
                    userDefaults.logError("applicationWillTerminate")
                    cleanupLiveActivities()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    userDefaults.logError("applicationWillTerminate")
                    cleanupLiveActivities()
                }
            }
        }
    }
}

extension VoiceMemoApp {
    func loadEnvironmentVariables() -> EnvironmentConfig {
        guard let admobKey = Bundle.main.object(forInfoDictionaryKey: "ADMOB_KEY") as? String,
              let recordAdmobKey = Bundle.main.object(forInfoDictionaryKey: "RECORD_ADMOB_KEY") as? String,
              let revenueCatKey = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_KEY") as? String,
              let playListAdmobKey = Bundle.main.object(forInfoDictionaryKey: "PLAYLIST_ADMOB_KEY") as? String
        else {
            fatalError("Required environment variables are missing in Info.plist")
        }

        return EnvironmentConfig(
            admobKey: admobKey,
            recordAdmobKey: recordAdmobKey,
            revenueCatKey: revenueCatKey,
            playListAdmobKey: playListAdmobKey
        )
    }

    struct EnvironmentConfig {
        let admobKey: String
        let recordAdmobKey: String
        let revenueCatKey: String
        let playListAdmobKey: String
    }

    func cleanupLiveActivities() {
        if #available(iOS 16.1, *) {
            Task {
                for activity in Activity<RecordActivityAttributes>.activities {
                    AppLogger.general.debug("Cleaning up background activity: \(activity.id)")
                    let finalContentState = RecordActivityAttributes.ContentState(emoji: "⏹️", recordingTime: 0, isPaused: false)
                    let finalActivityContent = ActivityContent(state: finalContentState, staleDate: Date())
                    await activity.end(finalActivityContent, dismissalPolicy: .immediate)
                }
            }
        }
    }
}

class BackgroundTaskManager {
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    init() {
        registerBackgroundTasks()
    }

    // Registering the traditional background task
    func registerBackgroundTask() {
        backgroundTask = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.endBackgroundTask()
        }
        assert(backgroundTask != .invalid)
    }

    func endBackgroundTask() {
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.entaku.VoiLog.background", using: nil) { task in
            guard let processingTask = task as? BGProcessingTask else { return }
            self.handleBackgroundTask(task: processingTask)
        }
    }

    private func handleBackgroundTask(task: BGProcessingTask) {
        scheduleAppRefresh()

        task.expirationHandler = {
            // Clean up if needed before the task expires
        }

        // Simulate a long-running task
        DispatchQueue.global().async {
            task.setTaskCompleted(success: true)
        }
    }

    // Schedule the next background task
    private func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.entaku.VoiLog.background")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            AppLogger.general.error("Could not schedule app refresh: \(error)")
        }
    }
}
