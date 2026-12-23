import Foundation

struct PaywallExperiment: Equatable {
    static let enabled = false
    static let key = "paywall_ja_compare_v1"
    enum Variant: String { case a = "A", b = "B" }
    enum Mode: String { case off, excluded, forced, live }
    let variant: Variant
    let mode: Mode

    @MainActor
    static func current() -> Self {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["VOILOG_PAYWALL"],
           let forced = Variant(rawValue: raw) {
            return Self(variant: forced, mode: .forced)
        }
        #endif
        return resolve(enabled: enabled, language: Bundle.main.preferredLocalizations.first, defaults: .standard)
    }

    static func resolve(enabled: Bool, language: String?, defaults: UserDefaults,
                        draw: () -> Bool = { Bool.random() }) -> Self {
        guard enabled else { return Self(variant: .a, mode: .off) }
        guard let language, ["ja", "en", "zh-Hans", "zh-Hant"].contains(where: {
            language == $0 || language.hasPrefix($0 + "-")
        }) else {
            return Self(variant: .a, mode: .excluded)
        }
        let variant = defaults.string(forKey: key).flatMap(Variant.init(rawValue:)) ?? (draw() ? .b : .a)
        defaults.set(variant.rawValue, forKey: key)
        return Self(variant: variant, mode: .live)
    }

    func parameters(_ fields: [String: Any], source: String) -> [String: Any] {
        fields.merging(["experiment_id": Self.key, "variant": variant.rawValue,
                        "experiment_mode": mode.rawValue, "source": source,
                        "paywall_language": Bundle.main.preferredLocalizations.first ?? "unknown"]) { _, new in new }
    }
}
