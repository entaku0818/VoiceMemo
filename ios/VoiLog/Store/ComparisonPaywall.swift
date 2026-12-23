import SwiftUI

struct ComparisonPaywall: View {
    @Binding var annual: Bool
    let annualAvailable: Bool
    let annualPrice: String
    let monthlyPrice: String
    let trial: IntroTrial?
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
                        Text(verbatim: "レコーダー").font(.system(size: 21, weight: .heavy))
                        Text(verbatim: "Premium").font(.system(size: 24, weight: .heavy)).foregroundStyle(purple)
                    }
                    .padding(.top, 5)
                    Text(verbatim: "無料版と、どう違う？")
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
                    HStack(spacing: 22) {
                        Button(action: restore) { Text(verbatim: "購入を復元").underline() }
                            .disabled(processing)
                        Link(destination: URL(string: "https://voilog.web.app/terms_of_service.html")!) {
                            Text(verbatim: "利用規約").underline()
                        }
                        Link(destination: URL(string: "https://voilog.web.app/privacy_policy.html")!) {
                            Text(verbatim: "プライバシー").underline()
                        }
                    }
                    .font(.subheadline).foregroundStyle(.secondary).tint(Color.secondary)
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
            row("", "機能", "無料", "Premium", scale)
            row("mic", "録音", "✓", "✓", scale)
            row("text.bubble", "AI文字起こし", "広告視聴で\(UserDefaultsClient.freeAdBasedTranscriptionLimit)回", "無制限", scale)
            row("play.rectangle", "広告", "あり", "なし", scale)
            row("waveform", "音声編集", "—", "✓", scale)
        }
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(rule))
    }

    private func row(_ icon: String, _ title: String, _ free: String, _ paid: String, _ scale: CGFloat) -> some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    if !icon.isEmpty { Image(systemName: icon).font(.title3).frame(width: 23) }
                    Text(verbatim: title).fontWeight(.bold)
                }
                .padding(.horizontal, 8)
                .frame(width: geometry.size.width * 0.38, alignment: .leading)
                Divider()
                Text(verbatim: free).fontWeight(icon.isEmpty ? .bold : .regular)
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
                    Text(verbatim: yearly ? "年額" : "月額").font(.title3.bold())
                    Spacer(minLength: 0)
                }
                Text(verbatim: amount.isEmpty ? "—" : amount + (yearly ? " / 年" : " / 月"))
                    .font(.title3).lineLimit(1).minimumScaleFactor(0.65)
                if yearly, let saving = Self.saving(annual: annualPrice, monthly: monthlyPrice) {
                    Text(verbatim: "\(saving)%お得").font(.subheadline.bold()).foregroundStyle(purple)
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

    static func saving(annual: String, monthly: String) -> Int? {
        func yen(_ value: String) -> Int? {
            guard value.range(of: #"^[¥￥]([0-9]{1,3}(,[0-9]{3})+|[0-9]+)$"#, options: .regularExpression) != nil,
                  let amount = Int(value.dropFirst().replacingOccurrences(of: ",", with: "")),
                  (1...100_000_000).contains(amount) else { return nil }
            return amount
        }
        guard let year = yen(annual), let month = yen(monthly) else { return nil }
        let saving = (month * 12 - year) * 100 / (month * 12)
        return saving > 0 ? saving : nil
    }
}
