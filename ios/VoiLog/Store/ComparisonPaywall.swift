import SwiftUI

struct ComparisonPaywall: View {
    @Binding var annual: Bool
    let annualAvailable: Bool
    let annualPrice: String
    let monthlyPrice: String
    let trial: IntroTrial?
    let saving: Int?
    let loading: Bool
    let processing: Bool
    let buy: () -> Void
    let restore: () -> Void

    private let bars: [CGFloat] = [14, 25, 39, 55, 39, 25, 14]
    private let purple = Color(red: 0.36, green: 0.04, blue: 0.85)
    private let blue = Color(red: 0.04, green: 0.38, blue: 1)
    private let rule = Color(white: 0.87)
    private var gradient: LinearGradient {
        LinearGradient(colors: [.blue, Color(red: 0.61, green: 0.15, blue: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }
    private var price: String { annual ? annualPrice : monthlyPrice }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(1, max(0.73, proxy.size.height / 900))
            ScrollView {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        ForEach(bars.indices, id: \.self) { index in
                            Capsule().frame(width: 5, height: bars[index] * scale)
                        }
                    }
                    .foregroundStyle(gradient)
                    .padding(.top, 6)
                    HStack(spacing: 5) {
                        Text(String(localized: "Recorder", table: "Comparison")).font(.system(size: 21, weight: .heavy))
                        Text(verbatim: "Premium").font(.system(size: 24, weight: .heavy)).foregroundStyle(purple)
                    }
                    .padding(.top, 5)
                    Text(String(localized: "Free vs. Premium", table: "Comparison"))
                        .font(.system(size: 35, weight: .heavy))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.vertical, 33 * scale)
                    table(scale)
                    HStack(spacing: 9) {
                        if annualAvailable { card(true, scale) }
                        card(false, scale)
                    }
                    .padding(.top, 55 * scale)
                    .padding(.horizontal, 2)
                    Button(action: buy) {
                        Group {
                            if loading || processing { ProgressView().tint(.white) } else {
                                Text(PaywallCopy.ctaTitle(isAnnual: annual, trial: trial))
                                    .font(.system(size: 24, weight: .bold))
                            }
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 64 * scale)
                        .background(gradient, in: Capsule())
                    }
                    .disabled(loading || processing || price.isEmpty)
                    .padding(.top, 22 * scale)
                    Text(PaywallCopy.disclosure(price: price, isAnnual: annual, trial: trial))
                        .font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                        .padding(.horizontal, 8).padding(.top, 14)
                    HStack(spacing: 16) {
                        Button(action: restore) { Text(String(localized: "Restore purchases", table: "Comparison")).underline() }
                            .disabled(processing)
                        Link(destination: URL(string: "https://voilog.web.app/terms_of_service.html")!) {
                            Text(String(localized: "Terms", table: "Comparison")).underline()
                        }
                        Link(destination: URL(string: "https://voilog.web.app/privacy_policy.html")!) {
                            Text(String(localized: "Privacy", table: "Comparison")).underline()
                        }
                    }
                    .font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(.secondary).tint(Color.secondary)
                    .frame(minHeight: 44).padding(.top, 5)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func table(_ scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            row("", String(localized: "Feature", table: "Comparison"),
                String(localized: "Free", table: "Comparison"), "Premium", scale)
            row("mic", String(localized: "Recording", table: "Comparison"), "✓", "✓", scale)
            row("text.bubble",
                String(localized: "AI transcription", table: "Comparison"),
                String(localized: "\(UserDefaultsClient.freeAdBasedTranscriptionLimit) uses with ads", table: "Comparison"),
                String(localized: "Unlimited", table: "Comparison"), scale)
            row("play.rectangle",
                String(localized: "Ads", table: "Comparison"),
                String(localized: "Yes", table: "Comparison"),
                String(localized: "No", table: "Comparison"), scale)
            row("waveform", String(localized: "Audio editing", table: "Comparison"), "—", "✓", scale)
        }
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(rule))
    }

    private func row(_ icon: String, _ title: String, _ free: String, _ paid: String, _ scale: CGFloat) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    if !icon.isEmpty { Image(systemName: icon).font(.title3).frame(width: 23) }
                    Text(verbatim: title).fontWeight(.bold).lineLimit(2)
                }
                .padding(.horizontal, 8)
                .frame(width: geometry.size.width * 0.38, alignment: .leading)
                Divider()
                Text(verbatim: free).lineLimit(2).multilineTextAlignment(.center).fontWeight(icon.isEmpty ? .bold : .regular)
                    .padding(.horizontal, 5).frame(maxWidth: .infinity)
                Divider()
                Text(verbatim: paid).bold().foregroundStyle(purple)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(purple.opacity(0.085))
            }
        }
        .font(.system(size: icon.isEmpty ? 18 : 16))
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(height: (icon.isEmpty ? 50 : 60) * scale)
        .background(icon.isEmpty ? Color(white: 0.96) : .white)
        .overlay(alignment: .top) { if !icon.isEmpty { Divider() } }
    }

    private func card(_ yearly: Bool, _ scale: CGFloat) -> some View {
        let selected = annual == yearly
        let amount = yearly ? annualPrice : monthlyPrice
        return Button { annual = yearly } label: {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? blue : .gray).font(.system(size: 25))
                    Text(yearly ? String(localized: "Annual", table: "Comparison")
                         : String(localized: "Monthly", table: "Comparison"))
                        .font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                }
                let unit = yearly ? String(localized: "/ 年", table: "Premium") : String(localized: "/ 月", table: "Premium")
                Text(verbatim: amount.isEmpty ? "—" : amount + " " + unit)
                    .font(.title3).lineLimit(1).minimumScaleFactor(0.65)
                if yearly, let saving {
                    Text(String(localized: "Save \(saving)%", table: "Comparison")).font(.subheadline.bold()).foregroundStyle(purple)
                        .padding(.horizontal, 16).padding(.vertical, 3)
                        .background(purple.opacity(0.1), in: Capsule())
                }
            }
            .padding(.horizontal, 14).padding(.top, 14 * scale)
            .frame(maxWidth: .infinity, minHeight: 126 * scale, alignment: .top)
            .contentShape(Rectangle())
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(selected ? blue : rule, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(loading || processing || amount.isEmpty)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
