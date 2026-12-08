import Foundation
import ComposableArchitecture
import SwiftUI
import UserNotifications

/// A separate namespace keeps recording prompts and per-recording reviews independent.
struct ReviewReminderClient {
    var schedule: (UUID, Date) async throws -> Void
    var scheduledDate: (UUID) async -> Date?
    var cancel: (UUID) -> Void
    var cancelRecordingPrompts: () -> Void = { NotificationScheduler.shared.cancelRetentionNotifications() }

    enum Failure: LocalizedError {
        case permissionDenied
        case pastDate

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return String(localized: "通知が許可されていません。設定アプリで通知を許可してください。", table: "ReviewReminder")
            case .pastDate:
                return String(localized: "未来の日時を選択してください。", table: "ReviewReminder")
            }
        }
    }

    func scheduleTracked(_ memoID: UUID, _ date: Date, update: Bool, analytics: FirebaseAnalyticsClient) async throws {
        do {
            try await schedule(memoID, date)
            analytics.recordGrowth(.reminderScheduled(update: update, .success))
        } catch {
            let outcome: RecordingGrowthEvent.ReminderOutcome
            switch error {
            case Failure.permissionDenied: outcome = .permissionDenied
            case Failure.pastDate: outcome = .invalidDate
            default: outcome = .systemFailure
            }
            analytics.recordGrowth(.reminderScheduled(update: update, outcome))
            throw error
        }
    }

    func cancelTracked(_ memoID: UUID, analytics: FirebaseAnalyticsClient) {
        cancel(memoID)
        analytics.recordGrowth(.reminderCancelled)
    }

    static func identifier(for memoID: UUID) -> String {
        "voilog_review_" + memoID.uuidString
    }

    static func request(memoID: UUID, date: Date, now: Date = Date()) throws -> UNNotificationRequest {
        guard date > now else { throw Failure.pastDate }
        let content = UNMutableNotificationContent()
        content.title = NotificationScheduler.appDisplayName
        // Never include the recording name, transcript, or speaker in lock-screen text.
        content.body = String(localized: "選んだ録音を振り返る時間です。", table: "ReviewReminder")
        content.sound = .default
        content.userInfo = [ReviewReminderNavigation.memoIDKey: memoID.uuidString]
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNNotificationRequest(identifier: identifier(for: memoID), content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }

    static func scheduleReminder(
        memoID: UUID, date: Date, status: UNAuthorizationStatus,
        authorize: () async throws -> Bool,
        add: (UNNotificationRequest) async throws -> Void
    ) async throws {
        let notification = try request(memoID: memoID, date: date)
        switch status {
        case .notDetermined:
            guard try await authorize() else { throw Failure.permissionDenied }
        case .authorized, .provisional, .ephemeral:
            break
        default:
            throw Failure.permissionDenied
        }
        try await add(notification)
    }

    static let live = Self(
        schedule: { memoID, date in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            try await scheduleReminder(
                memoID: memoID, date: date, status: settings.authorizationStatus,
                authorize: { try await center.requestAuthorization(options: [.alert, .sound]) },
                add: { try await center.add($0) }
            )
        },
        scheduledDate: { memoID in
            let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
            let trigger = requests.first { $0.identifier == identifier(for: memoID) }?.trigger as? UNCalendarNotificationTrigger
            return trigger?.nextTriggerDate()
        },
        cancel: { memoID in
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [identifier(for: memoID)])
            center.removeDeliveredNotifications(withIdentifiers: [identifier(for: memoID)])
        }
    )
}

extension Notification.Name {
    static let reviewReminderOpened = Notification.Name("voilog.reviewReminderOpened")
}

enum ReviewReminderNavigation {
    static let memoIDKey = "reviewMemoID"
    private static let pendingKey = "pendingReviewMemoID"

    static func memoID(from userInfo: [AnyHashable: Any]) -> UUID? {
        guard let value = userInfo[memoIDKey] as? String else { return nil }
        return UUID(uuidString: value)
    }

    static func receive(userInfo: [AnyHashable: Any], defaults: UserDefaults = .standard) {
        guard let memoID = memoID(from: userInfo) else { return }
        defaults.set(memoID.uuidString, forKey: pendingKey)
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .reviewReminderOpened, object: nil)
        }
    }

    static func takePendingMemoID(defaults: UserDefaults = .standard) -> UUID? {
        guard let value = defaults.string(forKey: pendingKey) else { return nil }
        defaults.removeObject(forKey: pendingKey)
        return UUID(uuidString: value)
    }
}

struct ReviewReminderView: View {
    let memoID: UUID
    var client: ReviewReminderClient = .live
    @Dependency(\.firebaseAnalytics) private var analytics
    @Environment(\.dismiss)
    private var dismiss
    @State private var date = Date().addingTimeInterval(3600)
    @State private var existingDate: Date?
    @State private var errorMessage: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(String(localized: "振り返る日時", table: "ReviewReminder"), selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    Text(String(localized: "通知に録音名や会話の内容は表示しません。", table: "ReviewReminder"))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let existingDate {
                    Section {
                        LabeledContent(String(localized: "設定済み", table: "ReviewReminder"), value: existingDate.formatted())
                        Button(String(localized: "振り返り通知を解除", table: "ReviewReminder"), role: .destructive) {
                            client.cancelTracked(memoID, analytics: analytics)
                            dismiss()
                        }
                        .accessibilityIdentifier("reviewReminderCancel")
                    }
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle(String(localized: "録音を振り返る通知", table: "ReviewReminder"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "閉じる", table: "ReviewReminder")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存", table: "ReviewReminder")) {
                        saving = true
                        errorMessage = nil
                        Task { @MainActor in
                            do {
                                try await client.scheduleTracked(memoID, date, update: existingDate != nil, analytics: analytics)
                                dismiss()
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                            saving = false
                        }
                    }
                    .disabled(saving)
                    .accessibilityIdentifier("reviewReminderSave")
                }
            }
            .task(id: memoID) {
                existingDate = await client.scheduledDate(memoID)
                if let existingDate { date = existingDate }
            }
        }
    }
}

extension ReviewReminderClient: DependencyKey {
    static var liveValue: Self { .live }
    static let testValue = Self(
        schedule: { _, _ in }, scheduledDate: { _ in nil }, cancel: { _ in }, cancelRecordingPrompts: {}
    )
}

extension DependencyValues {
    var reviewReminder: ReviewReminderClient {
        get { self[ReviewReminderClient.self] }
        set { self[ReviewReminderClient.self] = newValue }
    }
}
