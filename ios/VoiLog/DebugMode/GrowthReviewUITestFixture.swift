#if DEBUG
import SwiftUI
import ComposableArchitecture

/// Explicit UI-test-only content. Never reads or changes the user's recording store.
enum GrowthReviewUITestFixture {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--growth-review-ui-test")
    }

    static let practiceID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    static let meetingID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    @MainActor
    static func makeView() -> some View {
        let result = TranscriptionFeature.State.Result(
            transcription: "来月の展示会を確認します。資料は金曜日までに共有します。",
            segments: [
                .init(time: "0:00", speaker: "A", text: "来月の展示会を確認します。"),
                .init(time: "0:12", speaker: "B", text: "資料は金曜日までに共有します。")
            ], summary: "展示会の準備と資料共有の予定を確認。"
        )
        let date = Date(timeIntervalSince1970: 1_796_684_400)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("growth-review-fixture.wav")
        let rows = LockIsolated([
            VoiceMemoRepositoryClient.VoiceMemoVoice(
                uuid: practiceID, date: date, duration: 53, title: String(localized: "Presentation practice sample", table: "Growth"), url: url,
                text: "結論から伝える練習です。", timestampedText: nil,
                fileFormat: "wav", samplingFrequency: 44100, quantizationBitDepth: 16,
                numberOfChannels: 1, tags: [RecordingScene.presentation.rawValue]),
            VoiceMemoRepositoryClient.VoiceMemoVoice(
                uuid: meetingID, date: date.addingTimeInterval(-3600), duration: 53, title: String(localized: "Meeting sample", table: "Growth"), url: url,
                text: "会議の保存済みテキスト", timestampedText: nil,
                aiTranscriptionText: result.savedRepresentation,
                aiMeetingMinutesText: "議事録: 展示会の予算は十二万円。TODO: 見積もりを確認。",
                fileFormat: "wav", samplingFrequency: 44100, quantizationBitDepth: 16,
                numberOfChannels: 1, tags: [])
        ])
        let reminders = LockIsolated<[UUID: Date]>([:])
        let start = LockIsolated(Date())
        let repository = VoiceMemoRepositoryClient(
            insert: { _ in true }, selectAllData: { rows.value }, fetch: { _ in nil },
            delete: { id in rows.withValue { $0.removeAll { $0.uuid == id } } },
            update: { _ in }, updateTitle: { _, _ in },
            updateTags: { id, tags in rows.withValue { values in
                if let index = values.firstIndex(where: { $0.uuid == id }) { values[index].tags = tags }
            }
            },
            updateMeetingMinutes: { _, _ in }, syncToCloud: { false }, checkForDifferences: { false },
            restoreOrphanedRecordings: { 0 }
        )
        return withDependencies {
            $0.voiceMemoRepository = repository
            $0.userDefaults.hasPurchasedProduct = { true }
            $0.userDefaults.adBasedTranscriptionUnlockCount = { 0 }
            $0.userDefaults.playbackVolumeBoost = { 1 }
            $0.userDefaults.bool = { _ in false }
            $0.userDefaults.set = { _, _ in }
            if ProcessInfo.processInfo.arguments.contains("--growth-analytics-sdk-probe") {
                $0.firebaseAnalytics = .live
            } else {
                $0.firebaseAnalytics.logEvent = { _, _ in }
            }
            $0.nowPlayingClient.update = { _ in }
            $0.audioPlayer = AudioPlayerClient(
                play: { _, _, _, _, _ in
                    start.setValue(Date())
                    try await Task.sleep(nanoseconds: 3_600_000_000_000)
                    return true
                }, stop: { true },
                getCurrentTime: { min(52, Date().timeIntervalSince(start.value)) }
            )
            $0.reviewReminder = ReviewReminderClient(
                schedule: { id, date in
                    if ProcessInfo.processInfo.arguments.contains("--growth-denied-reminder") {
                        throw ReviewReminderClient.Failure.permissionDenied
                    }
                    reminders.withValue { $0[id] = date }
                },
                scheduledDate: { id in reminders.value[id] },
                cancel: { id in reminders.withValue { $0[id] = nil } }
            )
        } operation: {
            PlaybackView(store: Store(initialState: PlaybackFeature.State(hasPurchasedPremium: true)) {
                PlaybackFeature()
            })
            .dynamicTypeSize(ProcessInfo.processInfo.arguments.contains("--growth-large-type") ? .accessibility3 : .large)
        }
    }
}
#endif
