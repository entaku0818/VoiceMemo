import SwiftUI
import RevenueCat
import Dependencies

struct PaywallView: View {
    @State private var productName: String = ""
    @State private var productPrice: String = ""
    @State private var annualPrice: String = ""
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

    @Environment(\.colorScheme) var colorScheme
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // ヘッダー部分をよりモダンなデザインに
                ZStack {
                    LinearGradient(
                        gradient: Gradient(colors: [Color.blue.opacity(0.7), Color.purple.opacity(0.7)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(height: 200)
                    .cornerRadius(12)
                    .padding(.horizontal)

                    VStack(alignment: .center, spacing: 12) {
                        Text("Premium")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.white)

                        Text(String(localized: "AI文字起こしを使いこなす", table: "Premium"))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .padding(.bottom, 4)

                        Text(headerPriceLine)
                            .font(.system(size: 18, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 30)
                    // 文字がグラデーションのカードからはみ出さないよう、カードの内側に収める
                    .padding(.horizontal, 36)
                }
                .padding(.top, 20)

                // プレミアム機能のヘッダー
                HStack {
                    Spacer()
                    Image(systemName: "crown.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundColor(.yellow)

                    Text(String(localized: "プレミアム特典", table: "Premium"))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(colorScheme == .dark ? .white : .black)

                    Spacer()
                }
                .padding(.vertical, 20)

                // プラン選択
                HStack(spacing: 12) {
                    // 年額の商品が取れないとき（ストア側で未承認など）は "-" のカードを出さず月額だけにする
                    if isAnnualAvailable {
                        planButton(
                            title: String(localized: "年額", table: "Premium"),
                            price: annualPrice.isEmpty ? "-" : annualPrice,
                            unit: planUnit(String(localized: "/ 年", table: "Premium"), trial: annualTrial),
                            badge: String(localized: "お得", table: "Premium"),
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
                        badge: nil,
                        isSelected: !isAnnualSelected
                    ) {
                        isAnnualSelected = false
                    }
                    .disabled(isLoadingProducts || isProcessingPurchase || productPrice.isEmpty)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)

                // 機能リスト
                VStack(spacing: 24) {
                    // AI文字起こし機能
                    featureRow(
                        systemName: "sparkles",
                        title: String(localized: "AI文字起こし無制限", table: "Premium"),
                        description: String(localized: "高精度なAI文字起こしが無制限で使い放題！", table: "Premium"),
                        systemImage: true
                    )

                    // 広告非表示機能
                    featureRow(
                        systemName: "rectangle.slash",
                        title: String(localized: "広告なしの使用体験", table: "Premium"),
                        description: String(localized: "全ての広告が非表示に！", table: "Premium"),
                        systemImage: true
                    )

                    // iCloud同期機能
                    featureRow(
                        systemName: "icloud.and.arrow.up",
                        title: String(localized: "iCloud同期機能", table: "Premium"),
                        description: String(localized: "すべてのデータがiCloudで同期され、複数デバイスでの使用が可能に！", table: "Premium"),
                        systemImage: true
                    )

                    // 音声編集機能
                    featureRow(
                        systemName: "waveform",
                        title: String(localized: "音声編集機能", table: "Premium"),
                        description: String(localized: "音声の分割編集ができ、使いやすく整理できます！", table: "Premium"),
                        systemImage: true
                    )

                    // プレイリスト機能
                    featureRow(
                        systemName: "music.note.list",
                        title: String(localized: "プレイリストを無制限に作成", table: "Premium"),
                        description: String(localized: "通常3つまでのプレイリストを好きなだけ作成して、音声を整理できます！", table: "Premium"),
                        systemImage: true
                    )

                    // アイコンカスタマイズ機能
                    featureRow(
                        systemName: "app.badge",
                        title: String(localized: "アイコンカスタマイズ", table: "Premium"),
                        description: String(localized: "13色のカラーバリエーションからお気に入りのアイコンに変更できます！", table: "Premium"),
                        systemImage: true
                    )

                }
                .padding(.horizontal)

                Spacer().frame(minHeight: 30)

                // 購入ボタン
                Button(action: {
                    Task {
                        await purchaseProduct()
                    }
                }) {
                    VStack(spacing: 4) {
                        Text(PaywallCopy.ctaTitle(isAnnual: isAnnualSelected, trial: selectedTrial))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        Text(ctaSubtitle)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [Color.blue, Color.purple.opacity(0.8)]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .cornerRadius(16)
                    .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
                }
                .padding(.horizontal)
                .padding(.top, 10)
                .disabled(isLoadingProducts || isProcessingPurchase || selectedPrice.isEmpty)
                .overlay {
                    if isLoadingProducts || isProcessingPurchase {
                        ProgressView()
                    }
                }

                if !isLoadingProducts && !isProcessingPurchase && selectedPrice.isEmpty {
                    Button(String(localized: "再試行", table: "MeetingMinutes")) {
                        Task { await fetchProductInfo() }
                    }
                    .padding(.top, 8)
                }

                // サブスクリプション条件の説明（Guideline 3.1.2 対応）
                Text(PaywallCopy.disclosure(price: selectedPrice, isAnnual: isAnnualSelected, trial: selectedTrial))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)

                // リストアボタン
                Button(String(localized: "リストア購入", table: "Premium")) {
                    Task {
                        await restorePurchases()
                    }
                }
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(Color.gray.opacity(0.2))
                .foregroundColor(colorScheme == .dark ? .white : .black)
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(colorScheme == .dark ? Color.white.opacity(0.2) : Color.gray.opacity(0.3), lineWidth: 1)
                )
                .padding(.horizontal)
                .padding(.top, 12)
                .disabled(isProcessingPurchase)

                // フッター
                VStack(alignment: .center) {
                    HStack(alignment: .center, spacing: 20) {
                        Spacer()
                        Link(String(localized: "利用規約", table: "Premium"), destination: URL(string: "https://voilog.web.app/terms_of_service.html")!)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundColor(.blue)
                        Link(String(localized: "プライバシーポリシー", table: "Premium"), destination: URL(string: "https://voilog.web.app/privacy_policy.html")!)
                            .font(.system(size: 14, weight: .regular, design: .rounded))
                            .foregroundColor(.blue)
                        Spacer()
                    }
                }
                .padding(.vertical, 20)

                Spacer()
            }
            .onAppear {
                // PaywallViewが表示されたことをAnalyticsに記録
                analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallViewed, [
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
                analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallDismissed, [
                    "source": source,
                    "timestamp": Date().timeIntervalSince1970
                ])
            }
        }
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
            analytics.logEvent("paywall_products_loaded", [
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
            let (name, price) = try await monthly
            await MainActor.run {
                productName = name
                productPrice = price
            }
        } catch {
            logProductLoadFailure(error, plan: "pro")
            await MainActor.run {
                productPrice = ""
            }
        }
        do {
            let (_, price) = try await annual
            await MainActor.run {
                annualPrice = price
                isAnnualAvailable = true
            }
        } catch {
            logProductLoadFailure(error, plan: "annual")
            await MainActor.run {
                annualPrice = ""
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
        analytics.logEvent("paywall_products_failed", [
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
            analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseAttempted, [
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
                analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseCompleted, [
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
                    analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseCancelled, [
                        "product_name": name,
                        "product_price": price,
                        "has_trial": hasTrial,
                        "source": source,
                        "timestamp": Date().timeIntervalSince1970
                    ])
                } else {
                    analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallPurchaseFailed, [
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
            analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreAttempted, [
                "source": source,
                "product_name": "unknown",
                "timestamp": Date().timeIntervalSince1970
            ])
        }

        do {
            try await purchaseManager.restorePurchases()

            await MainActor.run {
                analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreCompleted, [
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
                analytics.logEvent(FirebaseAnalyticsClient.PaywallEvent.paywallRestoreFailed, [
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
    @ViewBuilder
    private func planButton(title: String, price: String, unit: String, badge: String?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if let badge = badge {
                    Text(badge)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.orange)
                        .cornerRadius(8)
                } else {
                    Spacer().frame(height: 18)
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isSelected ? .white : (colorScheme == .dark ? .white : .black))
                Text(price)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(isSelected ? .white : (colorScheme == .dark ? .white : .black))
                Text(unit)
                    .font(.system(size: 12, weight: .regular))
                    .multilineTextAlignment(.center)
                    .foregroundColor(isSelected ? .white.opacity(0.8) : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected
                        ? LinearGradient(colors: [Color.blue, Color.purple.opacity(0.8)], startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(colors: [Color.gray.opacity(0.1), Color.gray.opacity(0.1)], startPoint: .leading, endPoint: .trailing))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.clear : Color.gray.opacity(0.3), lineWidth: 1)
            )
        }
    }

    // 機能行の共通コンポーネント
    @ViewBuilder
    private func featureRow(image: Image? = nil, systemName: String? = nil, title: String, description: String, systemImage: Bool) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        gradient: Gradient(colors: [Color.blue.opacity(0.2), Color.purple.opacity(0.2)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 56, height: 56)

                if systemImage, let systemName = systemName {
                    Image(systemName: systemName)
                        .resizable().scaledToFit()
                        .frame(width: 30, height: 30)
                        .foregroundColor(Color.blue)
                } else if let image = image {
                    image
                        .resizable().scaledToFit()
                        .frame(width: 30, height: 30)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundColor(colorScheme == .dark ? .white : .black)

                Text(description)
                    .font(.system(size: 16, weight: .regular, design: .rounded))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
        .padding(.vertical, 8)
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
