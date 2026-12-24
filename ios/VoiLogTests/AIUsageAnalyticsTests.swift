import XCTest
import ComposableArchitecture
@testable import VoiLog

@MainActor
final class AIUsageAnalyticsTests: XCTestCase {
    private let events = LockIsolated<[String]>([])

    private var client: FirebaseAnalyticsClient {
        let events = events
        return FirebaseAnalyticsClient(logEvent: { name, fields in
            XCTAssertEqual(fields?.count, 1)
            let entry = fields?["source"] as? String ?? "missing"
            events.withValue { $0.append(name + "/" + entry) }
        }, setUserProperty: { _, _ in }, setUserId: { _ in })
    }

    func testTranscriptionAfterConsentAnd401RetryCountsOneOperation() async {
        let analytics = client
        let store = TestStore(initialState: TranscriptionFeature.State(audioURL: URL(fileURLWithPath: "/private/audio.m4a"))) {
            TranscriptionFeature(entry: .combined)
        } withDependencies: {
            $0.firebaseAnalytics = analytics
            $0.userDefaults.bool = { _ in false }
            $0.userDefaults.set = { _, _ in }
            $0.firebaseAuthClient.currentUserIDToken = { $0 ? "new" : "old" }
            $0.transcriptionClient.uploadURL = { token, _ in
                if token == "old" { throw TranscriptionError.serverError(401, "private") }
                return .init(uploadUrl: "secret", fileId: "id", blobName: "secret")
            }
            $0.transcriptionClient.uploadAudio = { _, _, _ in }
            $0.transcriptionClient.transcribe = { _, _, _ in
                .init(transcription: "private", segments: nil, summary: "private")
            }
        }
        await store.send(.startTapped) { $0.showAIConsent = true }
        XCTAssertTrue(events.value.isEmpty)
        await store.send(.aiConsentAccepted) { $0.showAIConsent = false; $0.status = .uploading }
        await store.receive(\._uploadCompleted) { $0.status = .transcribing }
        await store.receive(\._transcriptionCompleted) {
            $0.status = .done
            $0.result = .init(transcription: "private", segments: [], summary: "private")
            $0.savedText = $0.result?.savedRepresentation
        }
        XCTAssertEqual(events.value, ["ai_transcription_started/combined", "ai_transcription_completed/combined"])
    }

    func testMinutesFailureRetryAndSaveDoesNotRecount() async {
        let analytics = client
        let calls = LockIsolated(0)
        let result = MeetingMinutesResult(summary: "private", todos: [])
        let store = TestStore(initialState: MeetingMinutesFeature.State(transcriptionText: "secret")) {
            MeetingMinutesFeature(entry: .detail)
        } withDependencies: {
            $0.firebaseAnalytics = analytics
            $0.meetingMinutesClient = MeetingMinutesClient { _ in
                if calls.withValue({ $0 += 1; return $0 }) == 1 { throw MeetingMinutesError.generationFailed("private") }
                return result
            }
        }
        await store.send(.view(.generateTapped)) { $0.status = .generating }
        await store.receive(\._generationFailed) { $0.status = .failed("private") }
        await store.send(.view(.generateTapped)) { $0.status = .generating }
        await store.receive(\._generationCompleted) { $0.status = .done(result) }
        await store.send(.view(.saveTapped)) { $0.savedMinutes = result }
        await store.receive(\.delegate)
        XCTAssertEqual(events.value, [
            "ai_minutes_started/detail", "ai_minutes_failed/detail",
            "ai_minutes_started/detail", "ai_minutes_completed/detail"
        ])
    }

    func testCancellationIsNotFailure() async {
        for error in [CancellationError() as Error, URLError(.cancelled)] {
            do {
                try await client.measureAI(.transcription, entry: .standalone) { throw error }
                XCTFail("Must propagate cancellation")
            } catch {
                XCTAssertTrue(AIUsage.isCancellation(error))
            }
        }
        let pair = ["ai_transcription_started/standalone", "ai_transcription_cancelled/standalone"]
        XCTAssertEqual(events.value, pair + pair)
    }

    func testMinutesDuplicateTapAndEffectCancellation() async {
        let analytics = client
        let store = TestStore(initialState: MeetingMinutesFeature.State(transcriptionText: "private")) {
            MeetingMinutesFeature(entry: .combined)
        } withDependencies: {
            $0.firebaseAnalytics = analytics
            $0.meetingMinutesClient = MeetingMinutesClient { _ in
                try await Task.sleep(for: .seconds(60))
                return MeetingMinutesResult(summary: "", todos: [])
            }
        }
        let task = await store.send(.view(.generateTapped)) { $0.status = .generating }
        await store.send(.view(.generateTapped))
        await task.cancel()
        await store.finish()
        XCTAssertEqual(events.value, ["ai_minutes_started/combined", "ai_minutes_cancelled/combined"])
    }

    func testExposureOncePerPresentationOnlyForAI() {
        for source in ["feature_gate", "settings", "transcription_limit", "transcription_ad_skipped", "minutes_lock", "secret"] {
            var exposure = AIPaywallExposure()
            exposure.appeared(source: source, analytics: client)
            exposure.appeared(source: source, analytics: client)
        }
        XCTAssertEqual(events.value, [
            "ai_limit_paywall_viewed/transcription_limit", "ai_ad_skipped_paywall_viewed/transcription_ad_skipped",
            "ai_minutes_paywall_viewed/minutes_lock"
        ])
    }

    func testPromptReasonReachesParent() async {
        for reason in [PlaybackFeature.TranscriptionPromptReason.freeLimitReached, .adSkipped] {
            var state = VoiceAppFeature.State()
            state.playbackFeature.transcriptionPromptReason = reason
            state.playbackFeature.showTranscriptionPremiumPrompt = true
            let store = TestStore(initialState: state) { VoiceAppFeature() }
            await store.send(.playbackFeature(.view(.upgradeFromTranscriptionPrompt))) {
                $0.playbackFeature.showTranscriptionPremiumPrompt = false
            }
            await store.receive(\.playbackFeature.delegate) {
                $0.showPaywall = true
                $0.paywallSource = reason == .freeLimitReached ? .transcriptionLimit : .transcriptionAdSkipped
            }
        }
    }
}
