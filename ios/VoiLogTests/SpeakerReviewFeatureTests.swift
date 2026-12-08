import XCTest
import ComposableArchitecture
@testable import VoiLog

@MainActor
final class SpeakerReviewFeatureTests: XCTestCase {
    private var result: TranscriptionFeature.State.Result {
        .init(transcription: "全文", segments: [
            .init(time: "0:01", speaker: "A", text: "予算を確認"),
            .init(time: "0:12", speaker: "B", text: "来週の予定"),
            .init(time: "0:20", speaker: " A ", text: "資料を共有"),
            .init(time: "0:30", speaker: nil, text: "不明な発言")
        ], summary: "会議全体の要約")
    }

    func testSelectionFiltersWithoutChangingResult() async {
        let original = result
        let store = TestStore(initialState: SpeakerReviewFeature.State(result: original)) {
            SpeakerReviewFeature()
        }
        await store.send(.speakerSelected("A")) { $0.selectedSpeaker = "A" }
        XCTAssertEqual(store.state.result.segments(for: store.state.selectedSpeaker).map(\.text), ["予算を確認", "資料を共有"])
        XCTAssertEqual(store.state.result, original)
        await store.send(.speakerSelected("missing"))
        await store.send(.speakerSelected(nil)) { $0.selectedSpeaker = nil }
        XCTAssertEqual(store.state.result.segments(for: nil).count, 4)
    }

    func testReplacingResultClearsSelectionAndSharesOnlyNewResult() async {
        let original = result
        let replacement = TranscriptionFeature.State.Result(
            transcription: "新しい結果",
            segments: [.init(time: "0:04", speaker: "C", text: "差し替え後の発言")],
            summary: "新しい要約"
        )
        let store = TestStore(initialState: SpeakerReviewFeature.State(result: original)) {
            SpeakerReviewFeature()
        }
        await store.send(.speakerSelected("A")) { $0.selectedSpeaker = "A" }
        await store.send(.resultUpdated(replacement)) {
            $0.result = replacement
            $0.selectedSpeaker = nil
        }
        XCTAssertEqual(store.state.result.speakers, ["C"])
        XCTAssertEqual(store.state.result.reviewText(speaker: store.state.selectedSpeaker), "[0:04] C\n差し替え後の発言")
        await store.send(.speakerSelected("C")) { $0.selectedSpeaker = "C" }
        await store.send(.resultUpdated(replacement))
        XCTAssertEqual(store.state.selectedSpeaker, "C")
    }

    func testUnknownSpeakerCanBeReviewedSeparately() {
        XCTAssertEqual(result.speakers, ["A", "B", ""])
        XCTAssertEqual(result.segments(for: "").map(\.text), ["不明な発言"])
    }

    func testFilteredShareIncludesOnlySelectedSpeakerAndTimestamps() {
        let share = result.reviewText(speaker: "A")
        XCTAssertTrue(share.contains("[0:01] A"))
        XCTAssertTrue(share.contains("[0:20] A"))
        XCTAssertTrue(share.contains("資料を共有"))
        XCTAssertFalse(share.contains("来週の予定"))
        XCTAssertFalse(share.contains("会議全体の要約"))
        XCTAssertFalse(share.contains("不明な発言"))
    }

    func testStructuredResultsRoundTripAndRemainSearchable() {
        let restored = TranscriptionFeature.State.Result.restore(from: result.savedRepresentation)
        XCTAssertEqual(restored, result)
        XCTAssertTrue(restored.searchableText.contains("会議全体の要約"))
        XCTAssertTrue(restored.searchableText.contains("資料を共有"))
    }

    func testLegacyTextAndMalformedEnvelopeAreNeverDiscarded() {
        for text in ["旧録音の本文", "", "voilog-transcript-v1\n{broken}"] {
            let restored = TranscriptionFeature.State.Result.restore(from: text)
            XCTAssertEqual(restored.transcription, text)
            XCTAssertTrue(restored.segments.isEmpty)
            XCTAssertEqual(restored.reviewText(speaker: nil), text)
        }
    }

    func testCompletionAndResetRetainStructuredResultWithoutAnAPIRequest() async {
        let original = result
        let store = TestStore(initialState: TranscriptionFeature.State(audioURL: URL(fileURLWithPath: "/tmp/voice.m4a"))) {
            TranscriptionFeature()
        }
        await store.send(._transcriptionCompleted(original)) {
            $0.result = original
            $0.status = .done
            $0.savedText = original.savedRepresentation
        }
        await store.send(.reset) {
            $0.status = .idle
            $0.result = nil
        }
        XCTAssertEqual(TranscriptionFeature.State.Result.restore(from: store.state.savedText ?? ""), original)
    }
}
