import Foundation

struct PaywallExperiment: Equatable {
    static let key = "expe1c6dd3d7e"
    static let languageKey = "ios_compare_v1_language"
    static let control = "ios_compare_v1_a"
    static let treatment = "ios_compare_v1_b"
    static let baseline = "default"
    enum Variant: String { case a = "A", b = "B" }
    enum Mode: String { case off, excluded, forced, live, fallback }
    let variant: Variant
    let mode: Mode
    let offering: String
    let language: String

    static var forced: Variant? {
        #if DEBUG
        ProcessInfo.processInfo.environment["VOILOG_PAYWALL"].flatMap(Variant.init(rawValue:))
        #else
        nil
        #endif
    }

    static func normalized(_ locale: String?) -> String {
        guard let locale else { return "other" }
        return ["ja", "en", "zh-Hans", "zh-Hant"].first {
            locale == $0 || locale.hasPrefix($0 + "-")
        } ?? "other"
    }

    static func resolve(current: String?, language: String, validPair: Bool,
                        override: Variant? = nil) -> Self {
        if let override {
            return Self(variant: override, mode: .forced, offering: baseline, language: language)
        }
        guard normalized(language) != "other" else {
            return Self(variant: .a, mode: .excluded, offering: baseline, language: language)
        }
        if validPair, let current, [control, treatment].contains(current) {
            return Self(variant: current == treatment ? .b : .a, mode: .live,
                        offering: current, language: language)
        }
        return Self(variant: .a, mode: current == baseline ? .off : .fallback,
                    offering: baseline, language: language)
    }

    func parameters(_ fields: [String: Any], source: String) -> [String: Any] {
        fields.merging(["experiment_id": Self.key, "variant": variant.rawValue, "offering_id": offering,
                        "experiment_mode": mode.rawValue, "source": source, "entry_source": source,
                        "paywall_language": language]) { _, new in new }
    }
}

struct PaywallCatalog {
    struct Item {
        let plan: PaywallPlan
        let trial: IntroTrial?
        let packageID: String
        let productID: String
        let purchase: () async throws -> Void
    }

    let experiment: PaywallExperiment
    let monthly: Item?
    let annual: Item?

    func selected(annual selectedAnnual: Bool) -> Item? {
        selectedAnnual ? annual : monthly
    }
}
