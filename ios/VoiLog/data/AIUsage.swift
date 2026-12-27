import Foundation

enum AIUsage {
    // Analytics only. Propagate the same snapshot through retries without a user or request ID.
    @TaskLocal static var tier: AISubscription = .unknown

    static func annotate(_ request: inout URLRequest) {
        request.setValue("ios-" + tier.rawValue, forHTTPHeaderField: "X-AI-Usage")
    }

    enum Operation: String {
        case transcription = "ai_transcription"
        case minutes = "ai_minutes"
    }

    enum Entry: String {
        case standalone
        case combined
        case detail
        case shortcut
    }

    enum Phase: String {
        case started, completed, failed, cancelled
    }

    static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }
}

extension FirebaseAnalyticsClient {
    /// One logical operation includes authentication retries and internal work.
    func measureAI<Value>(
        _ operation: AIUsage.Operation,
        entry: AIUsage.Entry,
        work: () async throws -> Value
    ) async rethrows -> Value {
        let state = await subscriptionSnapshot()
        func record(_ phase: AIUsage.Phase) {
            logEvent(operation.rawValue + "_" + phase.rawValue, [
                "source": entry.rawValue, "entry_source": entry.rawValue, "subscription_state": state.rawValue
            ])
        }
        record(.started)
        do {
            let value = try await AIUsage.$tier.withValue(state) { try await work() }
            record(Task.isCancelled ? .cancelled : .completed)
            return value
        } catch {
            record(Task.isCancelled || AIUsage.isCancellation(error) ? .cancelled : .failed)
            throw error
        }
    }
}

/// GA4 can count these events even before a source dimension has been registered.
struct AIPaywallExposure {
    private var recorded = false

    mutating func appeared(source: String, analytics: FirebaseAnalyticsClient) {
        guard !recorded, let entry = PaywallSource(rawValue: source) else { return }
        let event: String
        switch entry {
        case .transcriptionLimit: event = "ai_limit_paywall_viewed"
        case .transcriptionAdSkipped: event = "ai_ad_skipped_paywall_viewed"
        case .minutesLock: event = "ai_minutes_paywall_viewed"
        default: return
        }
        recorded = true
        analytics.logEvent(event, ["source": entry.rawValue, "entry_source": entry.rawValue])
    }
}
