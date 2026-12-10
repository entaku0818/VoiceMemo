import Foundation

/// Reuses the existing local tag field without changing the data model. Unknown/custom tags are never removed.
enum RecordingScene: String, CaseIterable, Identifiable {
  case conversation = "voilog.scene.conversation"
  case meeting = "voilog.scene.meeting"
  case voicePractice = "voilog.scene.voicePractice"
  case presentation = "voilog.scene.presentation"

  var id: String { rawValue }
  var title: String {
    switch self {
    case .conversation: return String(localized: "Conversation", table: "Growth")
    case .meeting: return String(localized: "Meeting", table: "Growth")
    case .voicePractice: return String(localized: "Voice practice", table: "Growth")
    case .presentation: return String(localized: "Presentation practice", table: "Growth")
    }
  }
  var isPractice: Bool { self == .voicePractice || self == .presentation }

  static func replacingScene(in tags: [String], with scene: Self?) -> [String] {
    tags.filter { Self(rawValue: $0) == nil } + (scene.map { [$0.rawValue] } ?? [])
  }
}

struct RecordingSearchHit: Equatable, Identifiable {
  enum Source: String {
    case title, transcript, aiTranscript, minutes
    var label: String {
      switch self {
      case .title: return String(localized: "Recording name", table: "Growth")
      case .transcript: return String(localized: "Saved transcript", table: "Growth")
      case .aiTranscript: return String(localized: "AI transcript", table: "Growth")
      case .minutes: return String(localized: "Meeting minutes", table: "Growth")
      }
    }
  }
  var source: Source
  var excerpt: String
  var content: String
  var recordingTitle: String
  var id: String { source.rawValue }

  static func excerpt(in text: String, query: String) -> String? {
    guard !query.isEmpty, let range = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
    let start = text.index(range.lowerBound, offsetBy: -24, limitedBy: text.startIndex) ?? text.startIndex
    let end = text.index(range.upperBound, offsetBy: 64, limitedBy: text.endIndex) ?? text.endIndex
    return (start == text.startIndex ? "" : "…") + text[start..<end].replacingOccurrences(of: "\n", with: " ") + (end == text.endIndex ? "" : "…")
  }
}

extension PlaybackFeature.VoiceMemo {
  /// Prefer the user's note, then a transcript. Keep list rows compact even for long recordings.
  var listPreview: String? {
    let candidates = [text, TimestampedTranscription.fromJSON(timestampedText ?? "")?.fullText ?? "",
                      TranscriptionFeature.State.Result.restore(from: aiTranscriptionText).searchableText]
    for candidate in candidates {
      let preview = candidate.split { $0.isWhitespace }.joined(separator: " ")
      if !preview.isEmpty { return String(preview.prefix(180)) }
    }
    return nil
  }

  var scene: RecordingScene? { tags.compactMap(RecordingScene.init(rawValue:)).first }

  func matchesSceneFilter(_ filter: String) -> Bool {
    switch filter {
    case "all": return true
    case "unset": return scene == nil
    case "practice": return scene?.isPractice == true || tags.contains("練習")
    default: return tags.contains(filter)
    }
  }

  func searchHits(for query: String) -> [RecordingSearchHit] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [] }
    let aiText = TranscriptionFeature.State.Result.restore(from: aiTranscriptionText).searchableText
    return [
      (RecordingSearchHit.Source.title, title),
      (.transcript, text + "\n" + (timestampedText.flatMap(TimestampedTranscription.fromJSON)?.fullText ?? "")),
      (.aiTranscript, aiText),
      (.minutes, aiMeetingMinutesText)
    ].compactMap { source, content in
      RecordingSearchHit.excerpt(in: content, query: trimmed).map { RecordingSearchHit(source: source, excerpt: $0, content: content, recordingTitle: title) }
    }
  }
}
