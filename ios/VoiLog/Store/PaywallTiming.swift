import Foundation

enum PaywallTiming {
    // The purchase closure can suspend. Keep concurrent presentations independent.
    @TaskLocal static var purchaseFields: [String: String] = [:]
    private static let start = "timing.firstLaunch"
    private static let count = "timing.savedCount"
    private static let seconds = "timing.lastSeconds"
    private static let completed = "timing.transcribed"
    private static let exhausted = "timing.exhausted"
    private static let unlocks = "AdBasedTranscriptionUnlockCount"

    static func launch(_ defaults: UserDefaults = .standard, now: Date = Date()) {
        guard defaults.object(forKey: start) == nil,
              defaults.object(forKey: "appUsageCount") == nil,
              defaults.object(forKey: UserDefaultsKeys.firstLaunch) == nil,
              defaults.object(forKey: UserDefaultsKeys.firstRecordingCompleted) == nil,
              defaults.object(forKey: UserDefaultsKeys.recordingCompletedCount) == nil,
              defaults.object(forKey: unlocks) == nil else { return }
        defaults.set(now, forKey: start)
    }

    static func saved(_ duration: TimeInterval, defaults: UserDefaults = .standard) {
        defaults.set(defaults.integer(forKey: count) + 1, forKey: count)
        defaults.set(duration.isFinite && duration > 0 ? duration : 0, forKey: seconds)
    }

    static func transcribed(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: completed)
    }

    static func setUnlocks(_ value: Int, defaults: UserDefaults = .standard, now: Date = Date()) {
        let limit = UserDefaultsClient.freeAdBasedTranscriptionLimit
        if value < limit {
            defaults.removeObject(forKey: exhausted)
        } else if defaults.integer(forKey: unlocks) < limit {
            defaults.set(now, forKey: exhausted)
        }
        defaults.set(value, forKey: unlocks)
    }

    static func snapshot(_ defaults: UserDefaults = .standard, now: Date = Date()) -> [String: String] {
        let first = defaults.object(forKey: start) as? Date
        let saves = defaults.integer(forKey: count)
        let duration = defaults.double(forKey: seconds)
        let used = defaults.bool(forKey: completed)
        return [
            "pw_recordings": first == nil ? "unknown" : recordingBand(saves),
            "pw_age": age(first, now),
            "pw_transcribed": used ? "yes" : (first == nil ? "unknown" : "no"),
            "pw_quota": quota(defaults, now),
            "pw_last_duration": durationBand(duration, empty: first != nil && saves == 0)
        ]
    }

    private static func recordingBand(_ value: Int) -> String {
        switch value {
        case 0: return "none"
        case 1: return "one"
        case 2...4: return "r2_4"
        case 5...9: return "r5_9"
        case 10...29: return "r10_29"
        default: return "r30_plus"
        }
    }

    private static func age(_ first: Date?, _ now: Date) -> String {
        guard let first, now >= first else { return "unknown" }
        switch now.timeIntervalSince(first) / 86400 {
        case ..<1: return "d0"
        case ..<7: return "d1_6"
        case ..<30: return "d7_29"
        default: return "d30_plus"
        }
    }

    private static func durationBand(_ value: Double, empty: Bool) -> String {
        guard value > 0 else { return empty ? "none" : "unknown" }
        switch value {
        case ..<60: return "under_1m"
        case ..<300: return "m1_5"
        case ..<1800: return "m5_30"
        default: return "m30_plus"
        }
    }

    private static func quota(_ defaults: UserDefaults, _ now: Date) -> String {
        guard defaults.integer(forKey: unlocks) >= UserDefaultsClient.freeAdBasedTranscriptionLimit
        else { return "remaining" }
        guard let date = defaults.object(forKey: exhausted) as? Date, now >= date else { return "unknown" }
        return now.timeIntervalSince(date) < 300 ? "just_exhausted" : "exhausted"
    }
}
