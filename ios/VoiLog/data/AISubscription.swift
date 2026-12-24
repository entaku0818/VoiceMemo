import Foundation
import RevenueCat

enum AISubscription: String, Sendable {
    case free, trial, paid, unknown

    static func classify(
        active: Bool,
        period: PeriodType?,
        directAppStorePurchase: Bool,
        reliable: Bool
    ) -> Self {
        guard reliable else { return .unknown }
        guard active else { return .free }
        guard directAppStorePurchase else { return .unknown }
        switch period {
        case .trial: return .trial
        case .normal: return .paid
        default: return .unknown
        }
    }

    static func current() async -> Self {
        guard Purchases.isConfigured else { return .unknown }
        return await snapshot {
            let info = try await Purchases.shared.customerInfo(fetchPolicy: .fetchCurrent)
            let premium = info.entitlements["premium"]
            return classify(
                active: premium?.isActive == true,
                period: premium?.periodType,
                directAppStorePurchase: premium?.store == .appStore && premium?.ownershipType == .purchased,
                reliable: info.entitlements.verification != .failed && premium?.billingIssueDetectedAt == nil
                    && premium?.isSandbox != true
            )
        }
    }

    // Do not hold the operation open if the SDK request ignores cancellation.
    static func snapshot(
        timeout: Duration = .milliseconds(1500),
        fetch: @escaping @Sendable () async throws -> Self
    ) async -> Self {
        let (stream, continuation) = AsyncStream<Self>.makeStream()
        let request = Task {
            continuation.yield((try? await fetch()) ?? .unknown)
        }
        let deadline = Task {
            try await Task.sleep(for: timeout)
            continuation.finish()
        }
        defer {
            continuation.finish()
            request.cancel()
            deadline.cancel()
        }
        var iterator = stream.makeAsyncIterator()
        return await iterator.next() ?? .unknown
    }
}
