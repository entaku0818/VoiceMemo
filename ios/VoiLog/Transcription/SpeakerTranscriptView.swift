import SwiftUI
import ComposableArchitecture

extension TranscriptionFeature.State.Result {
    /// A marked envelope keeps legacy plain-text recordings readable without a database migration.
    private static let storagePrefix = "voilog-transcript-v1\n"

    var savedRepresentation: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard !segments.isEmpty || !summary.isEmpty,
              let data = try? encoder.encode(self),
              let json = String(data: data, encoding: .utf8) else { return transcription }
        return Self.storagePrefix + json
    }

    static func restore(from text: String) -> Self {
        guard text.hasPrefix(storagePrefix),
              let data = String(text.dropFirst(storagePrefix.count)).data(using: .utf8),
              let result = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self(transcription: text, segments: [], summary: "")
        }
        return result
    }

    var searchableText: String {
        ([transcription, summary] + segments.map(\.text)).joined(separator: "\n")
    }

    var speakers: [String] {
        var seen = Set<String>()
        return segments.map { Self.normalizedSpeaker($0.speaker) }.filter { seen.insert($0).inserted }
    }

    static func normalizedSpeaker(_ speaker: String?) -> String {
        speaker?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func segments(for speaker: String?) -> [TranscriptionClient.TranscriptionResponse.Segment] {
        guard let speaker else { return segments }
        return segments.filter { Self.normalizedSpeaker($0.speaker) == speaker }
    }

    /// Sharing a filtered speaker never includes another speaker or the whole-meeting summary.
    func reviewText(speaker: String?) -> String {
        guard !segments.isEmpty else { return transcription }
        return segments(for: speaker).map { segment in
            let label = Self.normalizedSpeaker(segment.speaker)
            return "[\(segment.time)]\(label.isEmpty ? "" : " \(label)")\n\(segment.text)"
        }.joined(separator: "\n\n")
    }
}

@Reducer
struct SpeakerReviewFeature {
    @ObservableState
    struct State: Equatable {
        var result: TranscriptionFeature.State.Result
        var selectedSpeaker: String?
        var isSharing = false
        var shareCompletionPending = false
    }

    enum Action: Equatable {
        case speakerSelected(String?)
        case shareStarted
        case sharePresentationDismissed
        case shareFinished(RecordingGrowthEvent.ShareOutcome)
        case resultUpdated(TranscriptionFeature.State.Result)
    }

    @Dependency(\.firebaseAnalytics) var analytics

    private func selection(_ speaker: String?) -> RecordingGrowthEvent.Speaker {
        guard let speaker else { return .all }
        return speaker.isEmpty ? .unassigned : .identified
    }

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .shareStarted:
                guard !state.shareCompletionPending else { return .none }
                state.isSharing = true
                state.shareCompletionPending = true
                analytics.recordGrowth(.speakerShareStarted(selection(state.selectedSpeaker)))
                return .none
            case .sharePresentationDismissed:
                state.isSharing = false // Completion handler is authoritative; dismissal is not completion.
                return .none
            case let .shareFinished(outcome):
                guard state.shareCompletionPending else { return .none }
                state.isSharing = false
                state.shareCompletionPending = false
                analytics.recordGrowth(.speakerShareFinished(outcome))
                return .none
            case let .resultUpdated(result):
                guard state.result != result else { return .none }
                state.result = result
                state.selectedSpeaker = nil
                state.isSharing = false
                state.shareCompletionPending = false
                return .none
            case let .speakerSelected(speaker):
                // Ignore stale/unknown picker values after a result changes.
                if let speaker, !state.result.speakers.contains(speaker) { return .none }
                guard state.selectedSpeaker != speaker else { return .none }
                state.selectedSpeaker = speaker
                analytics.recordGrowth(.speakerFilter(selection(speaker)))
                return .none
            }
        }
    }
}

/// Local review only: opening or filtering existing results performs no AI request.
struct SpeakerTranscriptView: View {
    let result: TranscriptionFeature.State.Result
    @State private var store: StoreOf<SpeakerReviewFeature>

    init(result: TranscriptionFeature.State.Result) {
        self.result = result
        _store = State(wrappedValue: Store(initialState: SpeakerReviewFeature.State(result: result)) {
            SpeakerReviewFeature()
        })
    }

    var body: some View {
        WithPerceptionTracking {
            VStack(alignment: .leading, spacing: 12) {
                if store.selectedSpeaker == nil && !store.result.summary.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(localized: "要約", table: "Transcription")).font(.subheadline.bold())
                        Text(store.result.summary).textSelection(.enabled)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.purple.opacity(0.06))
                }

                if store.result.speakers.contains(where: { !$0.isEmpty }) {
                    Picker(String(localized: "話者で絞り込む", table: "Transcription"), selection: Binding(
                        get: { store.selectedSpeaker },
                        set: { store.send(.speakerSelected($0)) }
                    )) {
                        Text(String(localized: "すべての話者", table: "Transcription")).tag(nil as String?)
                        ForEach(store.result.speakers, id: \.self) { speaker in
                            Text(speaker.isEmpty ? String(localized: "話者不明", table: "Transcription") : speaker)
                                .tag(Optional(speaker))
                        }
                    }
                    .accessibilityIdentifier("speakerReview.filter")
                    Text(String(localized: "話者ラベルは自動判定です。音声とあわせて確認してください。", table: "Transcription"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button { store.send(.shareStarted) } label: {
                    Label(String(localized: "表示中の文字起こしを共有", table: "Transcription"), systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("speakerReview.share")

                if store.result.segments.isEmpty {
                    Text(store.result.transcription)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    // Offsets refer to immutable positions in the original result, not filtered indices.
                    ForEach(Array(store.result.segments.enumerated()), id: \.offset) { _, segment in
                        if store.selectedSpeaker == nil ||
                            TranscriptionFeature.State.Result.normalizedSpeaker(segment.speaker) == store.selectedSpeaker {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(segment.time).monospacedDigit()
                                    if let speaker = segment.speaker, !speaker.isEmpty {
                                        Text(speaker).bold().foregroundStyle(speakerColor(speaker))
                                    }
                                }
                                .font(.caption)
                                Text(segment.text).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Divider()
                        }
                    }
                }
            }
            .padding()
        }
        .sheet(isPresented: Binding(
            get: { store.isSharing },
            set: { if !$0 { store.send(.sharePresentationDismissed) } }
        )) {
            ShareSheet(items: [store.result.reviewText(speaker: store.selectedSpeaker)]) { completed, failed in
                Task { @MainActor in
                    store.send(.shareFinished(failed ? .failed : (completed ? .completed : .cancelled)))
                }
            }
        }
        .onChange(of: result) { _, updatedResult in
            store.send(.resultUpdated(updatedResult))
        }
    }
}
