import Foundation

/// Closed payload vocabulary: user content and recording identifiers cannot be passed here.
enum RecordingGrowthEvent {
    enum Bucket: String, CaseIterable {
        case none, one, few, many
        init(count: Int) {
            switch count { case ...0: self = .none; case 1: self = .one; case 2...5: self = .few; default: self = .many }
        }
    }
    enum Scene: String, CaseIterable {
        case unset, conversation, meeting, voicePractice = "voice_practice", presentation, legacyPractice = "legacy_practice"
        init(_ scene: RecordingScene?) {
            switch scene { case .conversation: self = .conversation; case .meeting: self = .meeting
            case .voicePractice: self = .voicePractice; case .presentation: self = .presentation; case nil: self = .unset }
        }
        static func practice(_ memo: PlaybackFeature.VoiceMemo) -> Self? {
            if memo.scene?.isPractice == true { return Self(memo.scene) }
            return memo.tags.contains("練習") ? .legacyPractice : nil
        }
    }
    enum Filter: String, CaseIterable {
        case all, unset, practice, conversation, meeting, voicePractice = "voice_practice", presentation
        init?(_ value: String) {
            switch value {
            case "all": self = .all; case "unset": self = .unset; case "practice": self = .practice
            default:
                guard let scene = RecordingScene(rawValue: value) else { return nil }
                switch scene { case .conversation: self = .conversation; case .meeting: self = .meeting
                case .voicePractice: self = .voicePractice; case .presentation: self = .presentation }
            }
        }
    }
    enum Speaker: String, CaseIterable { case all, identified, unassigned }
    enum ShareOutcome: String, CaseIterable { case completed, cancelled, failed }
    enum ReminderOutcome: String, CaseIterable { case success, permissionDenied = "permission_denied", invalidDate = "invalid_date", systemFailure = "system_failure" }
    enum OpenOutcome: String, CaseIterable { case success, missing, deferred }
    enum PlaybackOutcome: String, CaseIterable { case requested, completed, failed }
    case sceneSet(Scene)
    case sceneFilter(Filter)
    case searchExecuted(Bucket)
    case searchOpened(RecordingSearchHit.Source)
    case practicePlayback(Scene, PlaybackOutcome)
    case speakerFilter(Speaker)
    case speakerShareStarted(Speaker)
    case speakerShareFinished(ShareOutcome)
    case reminderScheduled(update: Bool, ReminderOutcome)
    case reminderCancelled
    case reminderOpened(OpenOutcome)

    var name: String {
        switch self {
        case .sceneSet: return "recording_scene_set"
        case .sceneFilter: return "recording_scene_filtered"
        case .searchExecuted: return "recording_search_executed"
        case .searchOpened: return "recording_search_result_opened"
        case .practicePlayback: return "practice_playback"
        case .speakerFilter: return "speaker_review_filtered"
        case .speakerShareStarted: return "speaker_share_started"
        case .speakerShareFinished: return "speaker_share_finished"
        case .reminderScheduled: return "review_reminder_scheduled"
        case .reminderCancelled: return "review_reminder_cancelled"
        case .reminderOpened: return "review_reminder_opened"
        }
    }
    var parameters: [String: String] {
        var values = ["schema_version": "1"]
        switch self {
        case let .sceneSet(scene): values["scene"] = scene.rawValue; values["outcome"] = "applied"
        case let .sceneFilter(filter): values["filter"] = filter.rawValue
        case let .searchExecuted(bucket): values["result_bucket"] = bucket.rawValue
        case let .searchOpened(source): values["source"] = source.rawValue
        case let .practicePlayback(scene, outcome): values["scene"] = scene.rawValue; values["outcome"] = outcome.rawValue
        case let .speakerFilter(selection), let .speakerShareStarted(selection): values["selection"] = selection.rawValue
        case let .speakerShareFinished(outcome): values["outcome"] = outcome.rawValue
        case let .reminderScheduled(update, outcome): values["operation"] = update ? "update" : "set"; values["outcome"] = outcome.rawValue
        case .reminderCancelled: values["outcome"] = "requested"
        case let .reminderOpened(outcome): values["outcome"] = outcome.rawValue
        }
        return values
    }
}

extension FirebaseAnalyticsClient {
    func recordGrowth(_ event: RecordingGrowthEvent) {
        // Uses the existing SDK instance; never enables collection or changes consent settings.
        logEvent(event.name, event.parameters)
    }
}
