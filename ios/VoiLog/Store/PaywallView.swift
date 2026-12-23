import SwiftUI
import RevenueCat
import Dependencies

enum PremiumStyle {
    static let ink = Color(red: 0.035, green: 0.095, blue: 0.09)
    static let gold = Color(red: 0.91, green: 0.80, blue: 0.61)
    static let background = LinearGradient(
        colors: [Color(red: 0.10, green: 0.22, blue: 0.20), ink],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

struct PremiumWordmark: View {
    let compact: Bool

    var body: some View {
        let size: CGFloat = compact ? 23 : 36
        let style: Font.TextStyle = compact ? .title2 : .largeTitle
        let name = String(localized: "Recorder", table: "Premium")
        let recorder = Text(verbatim: name)
            .font(.custom("HiraMinProN-W3", size: compact ? 18 : 28, relativeTo: style))
        let premium = Text(verbatim: "Premium")
            .font(.custom("Didot-Italic", size: size, relativeTo: style))
        Text("\(recorder) \(premium)")
            .foregroundStyle(PremiumStyle.gold)
            .accessibilityLabel(Text(verbatim: "\(name) Premium"))
    }
}

struct PremiumMark: View {
    var body: some View {
        Image(systemName: "waveform")
            .font(.title2.weight(.light))
            .frame(width: 48, height: 48)
            .overlay(Circle().stroke(lineWidth: 0.8))
            .overlay(Circle().inset(by: 4).stroke(lineWidth: 0.4))
            .foregroundStyle(PremiumStyle.gold)
            .accessibilityHidden(true)
    }
}

struct PaywallView: View {
    @State private var monthlyPlan: PaywallPlan?
    @State private var annualPlan: PaywallPlan?
    private var productPrice: String { monthlyPlan?.price ?? "" }
    private var annualPrice: String { annualPlan?.price ?? "" }
    @State private var isAnnualSelected = true
    /// 年額プランの商品を取得できたか。取得に失敗したら年額のカードを隠し、月額を選択状態にする
    @State private var isAnnualAvailable = true
    @State private var showAlert = false
    @State private var alertMessage: String = ""
    @State private var offering: Offering?
    @State private var purchaseCompleted = false
    @State private var isLoadingProducts = true
    @State private var isProcessingPurchase = false
    /// StoreKit の introductory offer と適格判定から決めた無料トライアル（issue #232）
    @State private var monthlyTrial: IntroTrial?
    @State private var annualTrial: IntroTrial?

    private var selectedTrial: IntroTrial? { isAnnualSelected ? annualTrial : monthlyTrial }
    private var selectedPrice: String { isAnnualSelected ? annualPrice : productPrice }

    @Environment(\.presentationMode) var presentationMode
    @Dependency(\.firebaseAnalytics) var analytics

    var purchaseManager: PurchaseManagerProtocol
    /// 全画面（fullScreenCover）で出すときは閉じるボタンを表示する。NavigationLink で push する場合は戻るボタンがあるので不要。
    var showsCloseButton: Bool
    /// 開いたきっかけ（`PaywallSource.rawValue`）。購入までのイベントに付けて、きっかけ別の購入率を見る
    var source: String

    init(
        purchaseManager: PurchaseManagerProtocol,
        showsCloseButton: Bool = false,
        source: String = PaywallSource.featureGate.rawValue
    ) {
        self.purchaseManager = purchaseManager
        self.showsCloseButton = showsCloseButton
        self.source = source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "unknown" : source
    }

    @State private var experiment = PaywallExperiment.current()

    private func track(_ name: String, _ parameters: [String: Any]) {
        #if DEBUG
        if GrowthReviewUITestFixture.isEnabled { return }
        #endif
        analytics.logEvent(name, experiment.parameters(parameters, source: source))
    }

    private var original: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 12) {
                    PremiumMark()
                    PremiumWordmark(compact: false)
                    Text(String(localized: "AI文字起こし無制限", table: "Premium"))
                        .font(.custom("HiraMinProN-W6", size: 18, relativeTo: .headline))
                        .tracking(1.2)
                    if !headerPriceLine.isEmpty {
                        Text(headerPriceLine).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)

                if isLoadingProducts {
                    ProgressView().frame(maxWidth: .infinity)
                } else if selectedPrice.isEmpty {
                    Button(String(localized: "再試行", table: "MeetingMinutes")) {
                        Task { await fetchProductInfo() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(PremiumStyle.gold)
                } else {
                    // プラン選択
                    VStack(spacing: 8) {
                        // 年額の商品が取れないとき（ストア側で未承認など）は "-" のカードを出さず月額だけにする
                        if isAnnualAvailable {
                            planButton(
                                title: String(localized: "年額", table: "Premium"),
                                price: annualPrice.isEmpty ? "-" : annualPrice,
                                unit: planUnit(String(localized: "/ 年", table: "Premium"), trial: annualTrial),
                                isSelected: isAnnualSelected
                            ) {
                                isAnnualSelected = true
                            }
                            .disabled(isLoadingProducts || isProcessingPurchase || annualPrice.isEmpty)
                        }
                        planButton(
                            title: String(localized: "月額", table: "Premium"),
                            price: productPrice.isEmpty ? "-" : productPrice,
                            unit: planUnit(String(localized: "/ 月", table: "Premium"), trial: monthlyTrial),
                            isSelected: !isAnnualSelected
                        ) {
                            isAnnualSelected = false
                        }
                        .disabled(isLoadingProducts || isProcessingPurchase || productPrice.isEmpty)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)

                    // 購入ボタン
                    Button(action: {
                        Task {
                            await purchaseProduct()
                        }
                    }) {
                        VStack(spacing: 4) {
                            Text(PaywallCopy.ctaTitle(isAnnual: isAnnualSelected, trial: selectedTrial))
                                .font(.headline)
                                .tracking(0.8)
                                .foregroundStyle(PremiumStyle.ink)
                            Text(ctaSubtitle)
                                .font(.footnote)
                                .foregroundStyle(PremiumStyle.ink)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(PremiumStyle.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.horizontal)
                    .padding(.top, 10)
                    .disabled(isLoadingProducts || isProcessingPurchase || selectedPrice.isEmpty)
                    .overlay {
                        if isLoadingProducts || isProcessingPurchase {
                            ProgressView()
                        }
                    }

                    // サブスクリプション条件の説明（Guideline 3.1.2 対応）
                    Text(PaywallCopy.disclosure(price: selectedPrice, isAnnual: isAnnualSelected, trial: selectedTrial))
                        .font(.caption)
                        .lineSpacing(3)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)

                }

                // リストアボタン
                Button(String(localized: "リストア購入", table: "Premium")) {
                    Task {
                        await restorePurchases()
                    }
                }
                .font(.subheadline)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.top, 12)
                .disabled(isProcessingPurchase)

                Text(String(localized: "プレミアム特典", table: "Premium"))
                    .font(.custom("HiraMinProN-W6", size: 20, relativeTo: .title3))
                    .tracking(1.2)
                    .foregroundStyle(PremiumStyle.gold)
                    .padding(.horizontal)
                    .padding(.vertical, 16)

                // 機能リスト
                VStack(spacing: 14) {
                    // AI文字起こし機能
                    featureRow(
                        systemName: "sparkles",
                        title: String(localized: "AI文字起こし無制限", table: "Premium"),
                        description: String(localized: "高精度なAI文字起こしが無制限で使い放題！", table: "Premium")
                    )

                    // 広告非表示機能
                    featureRow(
                        systemName: "rectangle.slash",
                        title: String(localized: "広告なしの使用体験", table: "Premium"),
                        description: String(localized: "全ての広告が非表示に！", table: "Premium")
                    )

                    // iCloud同期機能
                    featureRow(
                        systemName: "icloud.and.arrow.up",
                        title: String(localized: "iCloud同期機能", table: "Premium"),
                        description: String(localized: "すべてのデータがiCloudで同期され、複数デバイスでの使用が可能に！", table: "Premium")
                    )

                    // 音声編集機能
                    featureRow(
                        systemName: "waveform",
                        title: String(localized: "音声編集機能", table: "Premium"),
                        description: String(localized: "音声の分割編集ができ、使いやすく整理できます！", table: "Premium")
                    )

                    // プレイリスト機能
                    featureRow(
                        systemName: "music.note.list",
                        title: String(localized: "プレイリストを無制限に作成", table: "Premium"),
                        description: String(localized: "通常3つまでのプレイリストを好きなだけ作成して、音声を整理できます！", table: "Premium")
                    )

                    // アイコンカスタマイズ機能
                    featureRow(
                        systemName: "app.badge",
                        title: String(localized: "アイコンカスタマイズ", table: "Premium"),
                        description: String(localized: "13色のカラーバリエーションからお気に入りのアイコンに変更できます！", table: "Premium")
                    )

                }
                .padding(.horizontal)

                Spacer().frame(minHeight: 30)

                // フッター
                VStack(alignment: .center) {
                    HStack(alignment: .center, spacing: 20) {
                        Spacer()
                        Link(String(localized: "利用規約", table: "Premium"), destination: URL(string: "https://voilog.web.app/terms_of_service.html")!)
                            .font(.footnote)
                            .foregroundStyle(PremiumStyle.gold)
                        Link(String(localized: "プライバシーポリシー", table: "Premium"), destination: URL(string: "https://voilog.web.app/privacy_policy.html")!)
                            .font(.footnote)
                            .foregroundStyle(PremiumStyle.gold)
                        Spacer()
                    }
                }
                .padding(.vertical, 20)

                Spacer()
            }
        }
    }

    var body: some View {
        let comparison = experiment.variant == .b
        Group {
            if comparison {
                ComparisonPaywall(
                    annual: $isAnnualSelected, annualAvailable: isAnnualAvailable,
                    annualPrice: annualPrice, monthlyPrice: productPrice, trial: selectedTrial,
                    saving: annualPlan?.savings(over: monthlyPlan),
                    loading: isLoadingProducts, processing: isProcessingPurchase,
                    buy: { Task { await purchaseProduct() } },
                    restore: { Task { await restorePurchases() } }
                )
            } else {
                original
            }
        }
        .onAppear {
            if experiment.mode == .live, Purchases.isConfigured {
                Purchases.shared.attribution.setAttributes([PaywallExperiment.key: experiment.variant.rawValue])
            }
            track(FirebaseAnalyticsClient.PaywallEvent.paywallViewed, [
                "timestamp": Date().timeIntervalSince1970,
                "source": source
            ])

            Task {
                await fetchProductInfo()
            }
        }
        .onDisappear {
            // 購入完了によるdismissはdismissedとして記録しない
            guard !purchaseCompleted else { return }
            track(FirebaseAnalyticsClient.PaywallEvent.paywallDismissed, [
                "source": source,
                "timestamp": Date().timeIntervalSince1970
            ])
        }
        .background {
            if comparison { Color.white.ignoresSafeArea() } else { PremiumStyle.background.ignoresSafeArea() }
        }
        .environment(\.colorScheme, comparison ? .light : .dark)
        .toolbarColorScheme(comparison ? .light : .dark, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .alert(isPresented: $showAlert) {
            Alert(title: Text(""), message: Text(alertMessage), dismissButton: .default(Text("OK")))
        }
        .overlay(alignment: .topTrailing) {
            if showsCloseButton {
                Button {
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 30))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.secondary, Color(uiColor: .systemGray5))
                }
                .padding(.top, 8)
                .padding(.trailing, 16)
                .accessibilityLabel(String(localized: "閉じる"))
            }
        }
    }

    /// ヘッダーの価格行。トライアルがあれば「7日間無料 → その後 ¥9,000/ 年」
    private var headerPriceLine: String {
        guard !selectedPrice.isEmpty else { return "" }
        let perPeriod = PaywallCopy.pricePerPeriod(price: selectedPrice, isAnnual: isAnnualSelected)
        guard let badge = PaywallCopy.trialBadge(selectedTrial) else { return perPeriod }
        return badge + " → " + String(localized: "その後 \(perPeriod)", table: "Premium")
    }

    /// 購入ボタンの2行目
    private var ctaSubtitle: String {
        let autoRenew = isAnnualSelected
            ? String(localized: "年（自動更新）", table: "Premium")
            : String(localized: "月（自動更新）", table: "Premium")
        guard selectedTrial != nil else { return selectedPrice + autoRenew }
        return String(localized: "その後 \(selectedPrice)", table: "Premium") + autoRenew
    }

    /// プランカードの単位行。トライアルがあれば2行目に「7日間無料」を足す
    private func planUnit(_ unit: String, trial: IntroTrial?) -> String {
        guard let badge = PaywallCopy.trialBadge(trial) else { return unit }
        return unit + "\n" + badge
    }

    // RevenueCat用の商品情報取得処理
    @MainActor
    func fetchProductInfo() async {
        guard !isProcessingPurchase else { return }
        isLoadingProducts = true
        defer {
            isLoadingProducts = false
            track("paywall_products_loaded", [
                "source": source,
                "monthly_available": !productPrice.isEmpty,
                "annual_available": !annualPrice.isEmpty
            ])
        }
        async let monthlyTrialResult = purchaseManager.fetchIntroTrial(isAnnual: false)
        async let annualTrialResult = purchaseManager.fetchIntroTrial(isAnnual: true)
        async let monthly = purchaseManager.fetchProPlan()
        async let annual = purchaseManager.fetchAnnualPlan()
        let (fetchedMonthlyTrial, fetchedAnnualTrial) = await (monthlyTrialResult, annualTrialResult)
        await MainActor.run {
            monthlyTrial = fetchedMonthlyTrial
            annualTrial = fetchedAnnualTrial
        }
        do {
            let plan = try await monthly
            await MainActor.run {
                monthlyPlan = plan
            }
        } catch {
            logProductLoadFailure(error, plan: "pro")
            await MainActor.run {
                monthlyPlan = nil
            }
        }
        do {
            let plan = try await annual
            await MainActor.run {
                annualPlan = plan
                isAnnualAvailable = true
            }
        } catch {
            logProductLoadFailure(error, plan: "annual")
            await MainActor.run {
                annualPlan = nil
                isAnnualAvailable = false
                isAnnualSelected = false
                if productPrice.isEmpty {
                    showAlert = true
                    alertMessage = String(localized: "製品情報の取得に失敗しました", table: "Premium")
                }
            }
        }
    }

    private func logProductLoadFailure(_ error: Error, plan: String) {
        track("paywall_products_failed", [
            "source": source,
            "product_name": plan,
            "error_code": PurchaseManager.analyticsErrorCode(error)
        ])
    }

    // RevenueCat用の購入処理
    @MainActor
    func purchaseProduct() async {
        guard !isLoadingProducts, !isProcessingPurchase, !selectedPrice.isEmpty else { return }
        isProcessingPurchase = true
        defer { isProcessingPurchase = false }
        // 以前は常に月額の商品名（多くは空）を送っていて、年額/月額の比率が見えなかった（issue #232）
        let name = isAnnualSelected ? "annual" : "pro"
        let hasTrial = selectedTrial != nil
        let price = isAnnualSelected ? annualPrice : productPrice

        await MainActor.run {
            track(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseAttempted, [
                "product_name": name,
                "product_price": price,
                "has_trial": hasTrial,
                "source": source,
                "timestamp": Date().timeIntervalSince1970
            ])
        }

        do {
            if isAnnualSelected {
                try await purchaseManager.purchaseAnnual()
            } else {
                try await purchaseManager.purchasePro()
            }

            await MainActor.run {
                track(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseCompleted, [
                    "product_name": name,
                    "product_price": price,
                    "has_trial": hasTrial,
                    "source": source,
                    "timestamp": Date().timeIntervalSince1970
                ])
                purchaseCompleted = true
                alertMessage = String(localized: "購入が完了しました！", table: "Premium")
                showAlert = true
                presentationMode.wrappedValue.dismiss()
            }
        } catch {
            let isCancelled = PurchaseManager.isCancellation(error)
            await MainActor.run {
                if isCancelled {
                    track(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseCancelled, [
                        "product_name": name,
                        "product_price": price,
                        "has_trial": hasTrial,
                        "source": source,
                        "timestamp": Date().timeIntervalSince1970
                    ])
                } else {
                    track(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseFailed, [
                        "product_name": name,
                        "product_price": price,
                        "has_trial": hasTrial,
                        "source": source,
                        "error_code": PurchaseManager.analyticsErrorCode(error),
                        "timestamp": Date().timeIntervalSince1970
                    ])
                    alertMessage = String(localized: "購入に失敗しました", table: "Premium")
                    showAlert = true
                }
            }
        }
    }

    // RevenueCat用のリストア処理
    @MainActor
    func restorePurchases() async {
        guard !isProcessingPurchase else { return }
        isProcessingPurchase = true
        defer { isProcessingPurchase = false }
        await MainActor.run {
            track(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreAttempted, [
                "source": source,
                "product_name": "unknown",
                "timestamp": Date().timeIntervalSince1970
            ])
        }

        do {
            try await purchaseManager.restorePurchases()

            await MainActor.run {
                track(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreCompleted, [
                    "source": source,
                    "product_name": "unknown",
                    "timestamp": Date().timeIntervalSince1970
                ])
                purchaseCompleted = true
                alertMessage = String(localized: "購入情報が復元しました！", table: "Premium")
                showAlert = true
                presentationMode.wrappedValue.dismiss()
            }
        } catch {
            await MainActor.run {
                track(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreFailed, [
                    "source": source,
                    "product_name": "unknown",
                    "error_code": PurchaseManager.analyticsErrorCode(error),
                    "timestamp": Date().timeIntervalSince1970
                ])
                alertMessage = String(localized: "リストアに失敗しました", table: "Premium")
                showAlert = true
            }
        }
    }

    // プラン選択ボタン
    private func planButton(title: String, price: String, unit: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? PremiumStyle.gold : Color.secondary)
                    .accessibilityHidden(true)
                Text(title).font(.headline)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(price).font(.custom("Baskerville-SemiBold", size: 24, relativeTo: .title3))
                    Text(unit).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding()
            .background(Color.white.opacity(isSelected ? 0.09 : 0.035), in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? PremiumStyle.gold : Color.secondary.opacity(0.25))
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func featureRow(systemName: String, title: String, description: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: systemName)
                .foregroundStyle(PremiumStyle.gold)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(description).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

struct PaywallView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PaywallView(purchaseManager: MockPurchaseManager())
                .previewLayout(.sizeThatFits)
                .environment(\.locale, .init(identifier: "ja"))
                .environment(\.colorScheme, .light)

            PaywallView(purchaseManager: MockPurchaseManager())
                .previewLayout(.sizeThatFits)
                .environment(\.locale, .init(identifier: "ja"))
                .environment(\.colorScheme, .dark)
                .background(.black)
        }
    }
}
