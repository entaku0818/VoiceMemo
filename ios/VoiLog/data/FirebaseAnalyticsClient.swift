import Foundation
import Dependencies
import FirebaseAnalytics
import os.log

// MARK: - Firebase Analytics Client
struct FirebaseAnalyticsClient {
    var logEvent: (String, [String: Any]?) -> Void
    var setUserProperty: (String?, String) -> Void
    var setUserId: (String?) -> Void
    var subscriptionSnapshot: @Sendable () async -> AISubscription = { .unknown }
}

// MARK: - Dependency Key
private enum FirebaseAnalyticsClientKey: DependencyKey {
    static let liveValue = FirebaseAnalyticsClient(
        logEvent: { eventName, parameters in
            if eventName == "ai_transcription_completed" { PaywallTiming.transcribed() }
            Analytics.logEvent(eventName, parameters: parameters)
        },
        setUserProperty: { value, property in
            Analytics.setUserProperty(value, forName: property)
        },
        setUserId: { userId in
            Analytics.setUserID(userId)
        },
        subscriptionSnapshot: { await AISubscription.current() }
    )

    static let previewValue = FirebaseAnalyticsClient(
        logEvent: { eventName, parameters in
            AppLogger.general.debug("Analytics Event: \(eventName), Parameters: \(String(describing: parameters))")
        },
        setUserProperty: { value, property in
            AppLogger.general.debug("Analytics User Property: \(property) = \(value ?? "nil")")
        },
        setUserId: { userId in
            AppLogger.general.debug("Analytics User ID: \(userId ?? "nil")")
        }
    )

    static let testValue: FirebaseAnalyticsClient = previewValue
}

extension DependencyValues {
    var firebaseAnalytics: FirebaseAnalyticsClient {
        get { self[FirebaseAnalyticsClientKey.self] }
        set { self[FirebaseAnalyticsClientKey.self] = newValue }
    }
}

extension FirebaseAnalyticsClient {
    /// Explicit adapter for opt-in SDK integration checks; does not enable collection.
    static var live: Self { FirebaseAnalyticsClientKey.liveValue }
}

// MARK: - Analytics Events
extension FirebaseAnalyticsClient {
    // Paywall関連のイベント
    enum PaywallEvent {
        static let paywallViewed = "paywall_viewed"
        static let paywallPurchaseAttempted = "paywall_purchase_attempted"
        static let paywallPurchaseCompleted = "paywall_purchase_completed"
        static let paywallPurchaseCancelled = "paywall_purchase_cancelled"
        static let paywallPurchaseFailed = "paywall_purchase_failed"
        static let paywallRestoreAttempted = "paywall_restore_attempted"
        static let paywallRestoreCompleted = "paywall_restore_completed"
        static let paywallRestoreFailed = "paywall_restore_failed"
        static let paywallDismissed = "paywall_dismissed"
        /// 月1回の自動課金案内を出した（parameter: trigger = launch / after_recording）。issue #228
        static let monthlyPaywallShown = "monthly_paywall_shown"
    }

    // Recording関連のイベント
    enum RecordingEvent {
        static let recordingStarted = "recording_started"
        static let recordingCompleted = "recording_completed"
        static let recordingSaved = "recording_saved"
        static let recordingCancelled = "recording_cancelled"
    }

    // Playback関連のイベント
    enum PlaybackEvent {
        static let playbackStarted = "playback_started"
        static let playbackCompleted = "playback_completed"
        static let playbackPaused = "playback_paused"
        static let playbackStopped = "playback_stopped"
    }

    // User Property Keys
    enum UserProperty {
        static let premiumUser = "premium_user"
        static let totalRecordings = "total_recordings"
        static let appVersion = "app_version"
    }
}
