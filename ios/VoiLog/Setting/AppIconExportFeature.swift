import ComposableArchitecture
import Foundation

@Reducer
struct AppIconExportFeature {
    struct ShareItem: Equatable, Identifiable {
        let url: URL
        var id: URL { url }
    }

    @ObservableState
    struct State: Equatable {
        var hasPurchasedPremium = false
        var code = "#0066CC"
        var png: Data?
        var previewHex: String?
        var errorMessage: String?
        var isExporting = false
        var shareItem: ShareItem?
        var color: AppIconRGB? { AppIconRGB(code) }
        var canExport: Bool {
            hasPurchasedPremium && !isExporting && png != nil && previewHex == color?.hex
        }
        var isIncomplete: Bool {
            let text = code.trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = text.hasPrefix("#") ? String(text.dropFirst()) : text
            return digits.utf8.count < 6 && digits.utf8.allSatisfy {
                (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
            }
        }
    }

    enum Action: Equatable {
        case onAppear
        case codeChanged(String)
        case normalizeCode
        case previewReady(String, Data)
        case previewFailed(String)
        case shareTapped
        case shareReady(URL)
        case shareFailed
        case shareDismissed
    }

    @Dependency(\.userDefaults)
    var defaults
    @Dependency(\.appIconImageClient)
    var imageClient
    private enum CancelID { case preview }

    var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .onAppear:
                if let saved = defaults.customAppIconHex(), let color = AppIconRGB(saved) {
                    state.code = color.hex
                }
                return render(&state)
            case let .codeChanged(code):
                guard state.hasPurchasedPremium, !state.isExporting else { return .none }
                state.code = code
                if let color = state.color { defaults.setCustomAppIconHex(color.hex) }
                return render(&state)
            case .normalizeCode:
                if let color = state.color { state.code = color.hex }
                return .none
            case let .previewReady(hex, data):
                guard state.color?.hex == hex else { return .none }
                state.previewHex = hex
                state.png = data
                return .none
            case let .previewFailed(hex):
                guard state.color?.hex == hex else { return .none }
                state.errorMessage = String(localized: "アイコン画像を作成できませんでした。もう一度お試しください。")
                return .none
            case .shareTapped:
                guard state.canExport, let color = state.color, let png = state.png else { return .none }
                state.code = color.hex
                state.errorMessage = nil
                state.isExporting = true
                return .run { send in
                    do {
                        let url = try await imageClient.snapshot(png, color)
                        await send(.shareReady(url))
                    } catch {
                        await send(.shareFailed)
                    }
                }
            case let .shareReady(url):
                state.isExporting = false
                state.shareItem = ShareItem(url: url)
                return .none
            case .shareFailed:
                state.isExporting = false
                state.errorMessage = String(localized: "アイコン画像を作成できませんでした。もう一度お試しください。")
                return .none
            case .shareDismissed:
                state.shareItem = nil
                return .none
            }
        }
    }

    private func render(_ state: inout State) -> Effect<Action> {
        state.png = nil
        state.previewHex = nil
        state.errorMessage = nil
        guard let color = state.color else { return .cancel(id: CancelID.preview) }
        return .run { send in
            do {
                let data = try await imageClient.render(color)
                try Task.checkCancellation()
                await send(.previewReady(color.hex, data))
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                await send(.previewFailed(color.hex))
            }
        }
        .cancellable(id: CancelID.preview, cancelInFlight: true)
    }
}
