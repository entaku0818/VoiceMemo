//
//  SwiftUIView.swift
//  VoiLog
//
//  Created by 遠藤拓弥 on 22.10.2022.
//

import SwiftUI
import ComposableArchitecture
import StoreKit
import os.log

@Reducer
struct SettingReducer {
    enum Action {
        case selectFileFormat(String)
        case samplingFrequency(Double)
        case quantizationBitDepth(Int)
        case numberOfChannels(Int)
        case microphonesVolume(Double)
        case revokeAIConsent
        case onAppear
        case startTutorial
        case delegate(DelegateAction)
        case showFeedbackForm
        case dismissFeedbackForm
        case toggleDailyReminder(Bool)
        case setDailyReminderTime(Date)
        case toggleTranscription(Bool)
        case showSupportDeveloperAlert
        case purchaseProduct
        case supported
        case dismissPurchaseConfirmAlert
        case dismissInfoAlert
        case restorePurchases
        case restoreResponse(Bool)
        case restoreRecordings
        case restoreRecordingsResponse(RestoreOutcome)
        case dismissRestoreRecordingsAlert
        case prepareDiagnostics
        case diagnosticsPrepared(String)
        case dismissDiagnostics
    }

    /// 復元の結果。端末内と iCloud で戻せた件数を分けて持つ
    struct RestoreOutcome: Equatable {
        var localCount: Int = 0
        var cloudCount: Int = 0
        /// iCloud を実際に確認できたか。未ログイン・圏外なら false
        var isCloudAvailable = false

        var total: Int { localCount + cloudCount }
    }

    @CasePathable
    enum DelegateAction: Equatable {
        case startTutorialRequested
        case recordingsRestored
    }

    @Dependency(\.userDefaults) var userDefaults
    @Dependency(\.voiceMemoRepository) var voiceMemoRepository

    var body: some ReducerOf<Self> {
        Reduce { state, action in
        switch action {
        case let .selectFileFormat(fileFormat):
            state.selectedFileFormat = fileFormat
            userDefaults.setSelectedFileFormat(fileFormat)
            return .none
        case let .samplingFrequency(rate):
            state.samplingFrequency = rate
            userDefaults.setSamplingFrequency(rate)
            return .none
        case let .quantizationBitDepth(bit):
            state.quantizationBitDepth = bit
            userDefaults.setQuantizationBitDepth(bit)
            return .none
        case let .numberOfChannels(number):
            state.numberOfChannels = number
            userDefaults.setNumberOfChannels(number)
            return .none
        case let .microphonesVolume(volume):
            state.microphonesVolume = volume
            userDefaults.setMicrophonesVolume(volume)
            return .none
        case .showSupportDeveloperAlert:
            if state.developerSupported { return .none }
            state.showPurchaseConfirmAlert = true
            return .none
        case .dismissPurchaseConfirmAlert:
            state.showPurchaseConfirmAlert = false
            return .none
        case .purchaseProduct:
            state.showPurchaseConfirmAlert = false
            return .run { send in
                do {
                    try await PurchaseManager.shared.startOneTimePurchase()
                    await send(.supported)
                } catch {
                    AppLogger.purchase.error("Purchase failed: \(error)")
                }
            }
        case .supported:
            state.developerSupported = true
            state.showPurchaseSuccessAlert = true
            userDefaults.setHasSupportedDeveloper(true)
            return .none
        case .revokeAIConsent:
            userDefaults.set(false, AIDataSharingConsent.transcriptionKey)
            userDefaults.set(false, AIDataSharingConsent.minutesKey)
            state.aiConsentRevoked = true
            return .none
        case .onAppear:
            state.aiConsentRevoked = false
            state.developerSupported = userDefaults.hasSupportedDeveloper()
            state.hasPurchasedPremium = userDefaults.hasPurchasedProduct()
            state.dailyReminderEnabled = UserDefaults.standard.bool(forKey: "DailyReminderEnabled")
            state.dailyReminderHour = UserDefaults.standard.object(forKey: "DailyReminderHour") as? Int ?? 9
            state.dailyReminderMinute = UserDefaults.standard.object(forKey: "DailyReminderMinute") as? Int ?? 0
            state.isTranscriptionEnabled = userDefaults.isTranscriptionEnabled()
            return .none
        case .restorePurchases:
            return .run { send in
                do {
                    try await PurchaseManager.shared.restorePurchases()
                    await send(.restoreResponse(true))
                } catch {
                    await send(.restoreResponse(false))
                }
            }
        case let .restoreResponse(success):
            if success {
                state.hasPurchasedPremium = true
                state.showRestoreSuccessAlert = true
            } else {
                state.showRestoreFailureAlert = true
            }
            return .none
        case .dismissInfoAlert:
            state.showPurchaseSuccessAlert = false
            state.showRestoreSuccessAlert = false
            state.showRestoreFailureAlert = false
            return .none
        case .startTutorial:
            return .send(.delegate(.startTutorialRequested))
        case .delegate:
            return .none
        case .showFeedbackForm:
            state.showFeedbackSheet = true
            return .none
        case .dismissFeedbackForm:
            state.showFeedbackSheet = false
            return .none
        case let .toggleDailyReminder(enabled):
            state.dailyReminderEnabled = enabled
            UserDefaults.standard.set(enabled, forKey: "DailyReminderEnabled")
            if enabled {
                NotificationScheduler.shared.scheduleDailyReminder(
                    hour: state.dailyReminderHour,
                    minute: state.dailyReminderMinute
                )
            } else {
                NotificationScheduler.shared.cancelDailyReminder()
            }
            return .none
        case let .toggleTranscription(enabled):
            state.isTranscriptionEnabled = enabled
            userDefaults.setIsTranscriptionEnabled(enabled)
            return .none
        case let .setDailyReminderTime(date):
            let hour = Calendar.current.component(.hour, from: date)
            let minute = Calendar.current.component(.minute, from: date)
            state.dailyReminderHour = hour
            state.dailyReminderMinute = minute
            UserDefaults.standard.set(hour, forKey: "DailyReminderHour")
            UserDefaults.standard.set(minute, forKey: "DailyReminderMinute")
            if state.dailyReminderEnabled {
                NotificationScheduler.shared.scheduleDailyReminder(hour: hour, minute: minute)
            }
            return .none
        case .restoreRecordings:
            guard !state.isRestoringRecordings else { return .none }
            state.isRestoringRecordings = true
            return .run { send in
                // 診断は「復元前の壊れた状態」を写したいので、必ず復元より先に集める
                let diagnostics = await voiceMemoRepository.collectRecoveryDiagnostics()
                diagnostics.reportIfDataLoss()

                let localCount = await voiceMemoRepository.restoreOrphanedRecordings()
                let cloud = await voiceMemoRepository.restoreFromCloud()
                await send(.restoreRecordingsResponse(RestoreOutcome(
                    localCount: localCount,
                    cloudCount: cloud.restoredCount,
                    isCloudAvailable: cloud.isCloudAvailable
                )))
            }
        case let .restoreRecordingsResponse(outcome):
            state.isRestoringRecordings = false
            state.restoreOutcome = outcome
            guard outcome.total > 0 else { return .none }
            return .send(.delegate(.recordingsRestored))
        case .dismissRestoreRecordingsAlert:
            state.restoreOutcome = nil
            return .none
        case .prepareDiagnostics:
            guard !state.isCollectingDiagnostics else { return .none }
            state.isCollectingDiagnostics = true
            return .run { send in
                let diagnostics = await voiceMemoRepository.collectRecoveryDiagnostics()
                await send(.diagnosticsPrepared(diagnostics.formatted()))
            }
        case let .diagnosticsPrepared(text):
            state.isCollectingDiagnostics = false
            state.diagnosticsText = text
            return .none
        case .dismissDiagnostics:
            state.diagnosticsText = nil
            return .none
        }
        }
    }

    @ObservableState
    struct State: Equatable {
        var selectedFileFormat: String
        var samplingFrequency: Double
        var quantizationBitDepth: Int
        var numberOfChannels: Int
        var microphonesVolume: Double
        var developerSupported: Bool
        var hasPurchasedPremium: Bool
        var aiConsentRevoked = false
        var showFeedbackSheet = false
        var dailyReminderEnabled = false
        var dailyReminderHour: Int = 9
        var dailyReminderMinute: Int = 0
        var isTranscriptionEnabled: Bool = {
            @Dependency(\.userDefaults) var userDefaults
            return userDefaults.isTranscriptionEnabled()
        }()
        var showPurchaseConfirmAlert = false
        var showPurchaseSuccessAlert = false
        var showRestoreSuccessAlert = false
        var showRestoreFailureAlert = false
        var isRestoringRecordings = false
        /// 復元実行の結果。nil のあいだは結果アラートを出さない
        var restoreOutcome: RestoreOutcome?
        var isCollectingDiagnostics = false
        /// 共有シートに出す診断本文。nil のあいだはシートを出さない
        var diagnosticsText: String?

        var dailyReminderDate: Date {
            var components = DateComponents()
            components.hour = dailyReminderHour
            components.minute = dailyReminderMinute
            return Calendar.current.date(from: components) ?? Date()
        }
    }
}

// MARK: - SettingView

struct SettingView: View {
    @SwiftUI.Bindable var store: StoreOf<SettingReducer>
    @Environment(\.colorScheme) var colorScheme
    let admobUnitId: String
    @State private var showAdPrivacyError = false

    var body: some View {
        VStack {
            if !store.hasPurchasedPremium {
                PremiumBannerView(colorScheme: colorScheme)
            }

            List {
                audioSettingsSection
                generalSection
                purchaseSection
                notificationSection
                transcriptionSection
                adPrivacySection
                recoverySection
                DeveloperAppsSectionView()

                #if DEBUG
                debugSection
                #endif
            }
        }
        .onAppear { store.send(.onAppear) }
        .listStyle(GroupedListStyle())
        .fullScreenCover(isPresented: Binding(
            get: { store.showFeedbackSheet },
            set: { if !$0 { store.send(.dismissFeedbackForm) } }
        )) {
            FeedbackFormView()
        }
        .alert(String(localized: "開発者を支援する", table: "Settings"), isPresented: Binding(
            get: { store.showPurchaseConfirmAlert },
            set: { if !$0 { store.send(.dismissPurchaseConfirmAlert) } }
        )) {
            Button(String(localized: "次へ", table: "Settings")) { store.send(.purchaseProduct) }
            Button("キャンセル", role: .cancel) { store.send(.dismissPurchaseConfirmAlert) }
        } message: {
            Text(String(localized: "ご支援いただける場合は次の画面で購入お願いいたします。開発費用に利用させていただきます。", table: "Settings"))
        }
        .alert(String(localized: "サポートありがとうございます！", table: "Settings"), isPresented: Binding(
            get: { store.showPurchaseSuccessAlert },
            set: { if !$0 { store.send(.dismissInfoAlert) } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(String(localized: "いただいたサポートは開発費用として大切に利用させていただきます。", table: "Settings"))
        }
        .alert(String(localized: "購入を復元しました", table: "Settings"), isPresented: Binding(
            get: { store.showRestoreSuccessAlert },
            set: { if !$0 { store.send(.dismissInfoAlert) } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(String(localized: "プレミアム機能が利用可能になりました。", table: "Settings"))
        }
        .alert(String(localized: "復元に失敗しました", table: "Settings"), isPresented: Binding(
            get: { store.showRestoreFailureAlert },
            set: { if !$0 { store.send(.dismissInfoAlert) } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(String(localized: "購入履歴が見つかりませんでした。", table: "Settings"))
        }
        .alert(
            (store.restoreOutcome?.total ?? 0) > 0
                ? String(localized: "録音を復元しました", table: "Settings")
                : String(localized: "復元できる録音はありませんでした", table: "Settings"),
            isPresented: Binding(
                get: { store.restoreOutcome != nil },
                set: { if !$0 { store.send(.dismissRestoreRecordingsAlert) } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let outcome = store.restoreOutcome {
                Text(Self.restoreMessage(for: outcome))
            }
        }
        .sheet(isPresented: Binding(
            get: { store.diagnosticsText != nil },
            set: { if !$0 { store.send(.dismissDiagnostics) } }
        )) {
            DiagnosticsShareView(text: store.diagnosticsText ?? "") {
                store.send(.dismissDiagnostics)
            }
        }
        .alert(String(localized: "Ad privacy", table: "Settings"), isPresented: $showAdPrivacyError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(String(localized: "Ad privacy settings could not be loaded. Please try again.", table: "Settings"))
        }

        if !store.hasPurchasedPremium {
            AdmobBannerView(unitId: admobUnitId).frame(height: AdmobBannerView.adaptiveHeight)
        }
    }

    @ViewBuilder
    private var adPrivacySection: some View {
        if AdConsentManager.shared.shouldShowPrivacyOptions {
            Section(header: Text(String(localized: "Ad privacy", table: "Settings"))) {
                Button(String(localized: "Manage ad privacy", table: "Settings")) {
                    AdConsentManager.shared.presentPrivacyOptions { success in
                        showAdPrivacyError = !success
                    }
                }
                .disabled(AdConsentManager.shared.isGatheringConsent
                          || AdConsentManager.shared.isPresentingConsentForm)
            }
        }
    }

    @ViewBuilder
    private var audioSettingsSection: some View {
        Section(header: Text(String(localized: "音声設定", table: "Settings"))) {
            NavigationLink(destination: FileFormatView(store: store)) {
                HStack {
                    Text(String(localized: "ファイル形式"))
                    Spacer()
                    Text(store.selectedFileFormat)
                }
            }

            NavigationLink(destination: SamplingFrequencyView(store: store)) {
                HStack {
                    Text(String(localized: "サンプリング周波数"))
                    Spacer()
                    Text("\(String(store.samplingFrequency))Hz")
                }
            }

            NavigationLink(destination: QuantizationBitDepthView(store: store)) {
                HStack {
                    Text(String(localized: "量子化ビット数", table: "Settings"))
                    Spacer()
                    Text("\(store.quantizationBitDepth)bit")
                }
            }

            #if DEBUG
            NavigationLink(destination: NumberOfChannelsView(store: store)) {
                HStack {
                    Text(String(localized: "チャネル", table: "Settings"))
                    Spacer()
                    Text("\(store.numberOfChannels)")
                }
            }
            #endif
        }
    }

    @ViewBuilder
    private var recoverySection: some View {
        Section(
            header: Text(String(localized: "録音の復元", table: "Settings")),
            footer: Text(String(
                localized: """
                一覧から録音が消えても、音声ファイル自体は端末内やiCloudに残っていることがあります。\
                両方を調べて一覧に戻します。タイトル・タグ・文字起こしは復元されず、録音日時からタイトルを付け直します。
                復元できない場合は「診断情報を共有」で状況をコピーし、お問い合わせに添付してください。
                """,
                table: "Settings"
            ))
        ) {
            Button {
                store.send(.restoreRecordings)
            } label: {
                HStack {
                    Text(String(localized: "消えた録音を復元", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    if store.isRestoringRecordings {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(.blue)
                    }
                }
            }
            .disabled(store.isRestoringRecordings)

            Button {
                store.send(.prepareDiagnostics)
            } label: {
                HStack {
                    Text(String(localized: "診断情報を共有", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    if store.isCollectingDiagnostics {
                        ProgressView()
                    } else {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(.blue)
                    }
                }
            }
            .disabled(store.isCollectingDiagnostics)
        }
    }

    /// 復元結果の本文。「どこから何件戻ったか」「何が戻らないか」まで書く
    static func restoreMessage(for outcome: SettingReducer.RestoreOutcome) -> String {
        if outcome.localCount > 0 && outcome.cloudCount > 0 {
            return String(
                format: String(
                    localized: "端末内から%1$d件、iCloudから%2$d件の録音を一覧に戻しました。タイトルは録音日時から付け直しています。",
                    table: "Settings"
                ),
                outcome.localCount, outcome.cloudCount
            )
        }
        if outcome.cloudCount > 0 {
            return String(
                format: String(
                    localized: "iCloudから%d件の録音を一覧に戻しました。タイトル・文字起こしも一緒に戻っています。",
                    table: "Settings"
                ),
                outcome.cloudCount
            )
        }
        if outcome.localCount > 0 {
            return String(
                format: String(
                    localized: "端末内から%d件の録音を一覧に戻しました。タイトルは録音日時から付け直しているため、必要に応じて変更してください。",
                    table: "Settings"
                ),
                outcome.localCount
            )
        }
        if outcome.isCloudAvailable {
            return String(localized: """
                端末内とiCloudの両方を調べましたが、一覧に無い録音は見つかりませんでした。\
                端末からファイルごと削除された録音は、この方法では戻せません。
                """, table: "Settings")
        }
        return String(localized: """
            端末内を調べましたが、一覧に無い録音は見つかりませんでした。\
            iCloudにサインインすると、iCloudに同期済みの録音も確認できます。
            """, table: "Settings")
    }

    @ViewBuilder
    private var generalSection: some View {
        Section(header: Text("")) {
            Button {
                store.send(.startTutorial)
            } label: {
                HStack {
                    Text(String(localized: "チュートリアルを再開", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    Image(systemName: "questionmark.circle")
                        .foregroundColor(.blue)
                }
            }

            NavigationLink(destination: AboutSimpleRecoder()) {
                Text(String(localized: "アプリについて", table: "Settings"))
            }

            NavigationLink(destination: FAQScreen()) {
                HStack {
                    Text(String(localized: "よくある質問", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    Image(systemName: "questionmark.circle")
                        .foregroundColor(.blue)
                }
            }

            NavigationLink(
                destination: AppIconSettingView(
                    store: Store(
                        initialState: AppIconFeature.State(
                            hasPurchasedPremium: store.hasPurchasedPremium
                        )
                    ) {
                        AppIconFeature()
                    }
                )
            ) {
                HStack {
                    Text(String(localized: "アイコンカスタマイズ", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    if !store.hasPurchasedPremium {
                        Image(systemName: "crown.fill")
                            .foregroundColor(.yellow)
                            .font(.caption)
                    }
                }
            }

            .accessibilityIdentifier("settingsAppIcon")

            Button {
                store.send(.showFeedbackForm)
            } label: {
                HStack {
                    Text(String(localized: "フィードバック"))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Button {
                store.send(.showSupportDeveloperAlert)
            } label: {
                HStack {
                    Text(String(localized: "開発者を支援する", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    if store.developerSupported {
                        Text(String(localized: "購入済", table: "Settings"))
                            .foregroundColor(Color("Black"))
                        Image(systemName: "checkmark")
                            .foregroundColor(.green)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var purchaseSection: some View {
        Section(header: Text(String(localized: "購入", table: "Settings"))) {
            Button {
                store.send(.restorePurchases)
            } label: {
                HStack {
                    Text(String(localized: "購入を復元", table: "Settings"))
                        .foregroundColor(Color("Black"))
                    Spacer()
                    Image(systemName: "arrow.counterclockwise")
                        .foregroundColor(.blue)
                }
            }
        }
    }

    @ViewBuilder
    private var notificationSection: some View {
        Section(header: Text(String(localized: "通知設定", table: "Settings"))) {
            Toggle(String(localized: "毎日のリマインダー", table: "Settings"), isOn: Binding(
                get: { store.dailyReminderEnabled },
                set: { store.send(.toggleDailyReminder($0)) }
            ))
            if store.dailyReminderEnabled {
                DatePicker(
                    String(localized: "時刻", table: "Settings"),
                    selection: Binding(
                        get: { store.dailyReminderDate },
                        set: { store.send(.setDailyReminderTime($0)) }
                    ),
                    displayedComponents: .hourAndMinute
                )
            }
        }
    }

    @ViewBuilder
    private var transcriptionSection: some View {
        Section(header: Text(String(localized: "文字起こし"))) {
            Toggle(String(localized: "文字起こし"), isOn: Binding(
                get: { store.isTranscriptionEnabled },
                set: { store.send(.toggleTranscription($0)) }
            ))
            Button(String(localized: "Reset AI sharing permissions", table: "Transcription")) {
                store.send(.revokeAIConsent)
            }
            if store.aiConsentRevoked {
                Text(String(localized: "AI sharing permissions have been reset. Future requests require consent again.", table: "Transcription"))
                    .font(.footnote)
            }
        }
    }

    #if DEBUG
    private var debugSection: some View {
        Section(header: Text(String(localized: "デバッグ", table: "Settings"))) {
            NavigationLink(destination: ErrorLogsView()) {
                Text(String(localized: "エラーログを見る", table: "Settings"))
            }
            NavigationLink(destination: AdDebugView()) {
                Text(String(localized: "広告テスト", table: "Settings"))
            }
            NavigationLink(destination: ScreenshotPreviewView()) {
                Text(String(localized: "スクリーンショットプレビュー", table: "Settings"))
            }
        }
    }
    #endif
}

// MARK: - PremiumBannerView

private struct PremiumBannerView: View {
    let colorScheme: ColorScheme
    /// 年額のトライアル。対象外・判定前は nil で、無料表記を出さない。issue #233
    @State private var annualTrial: IntroTrial?

    var body: some View {
        NavigationLink(destination: PaywallView(purchaseManager: PurchaseManager.shared, source: PaywallSource.settings.rawValue)) {
            HStack {
                Image(systemName: "music.mic.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40, height: 40)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .purple)
                VStack(alignment: .leading) {
                    if let badge = PaywallCopy.trialBadge(annualTrial) {
                        Text(badge)
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                    }
                    Text(String(localized: "プレミアムサービス", table: "Settings"))
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                }
                Spacer()
                Text(String(localized: "詳細をタップ", table: "Settings"))
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
            }
            .padding()
            .background(
                Rectangle()
                    .fill(Color.black)
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(colorScheme == .dark ? Color.white : Color.clear, lineWidth: 1)
                    )
            )
            .padding(.horizontal, 20)
        }
        .task {
            annualTrial = await PurchaseManager.shared.fetchIntroTrial(isAnnual: true)
        }
    }
}

// MARK: - SelectionListView

private struct SelectionListView<Item: CaseIterable & Hashable>: View {
    let title: String
    let items: [Item]
    let itemLabel: (Item) -> String
    let isSelected: (Item) -> Bool
    let onSelect: (Item) -> Void

    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        List {
            ForEach(items, id: \.self) { item in
                Button {
                    onSelect(item)
                    presentationMode.wrappedValue.dismiss()
                } label: {
                    HStack {
                        Text(itemLabel(item))
                        Spacer()
                        if isSelected(item) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        }
        .listStyle(GroupedListStyle())
        .navigationTitle(title)
    }
}

// MARK: - Audio Setting Selection Views

struct FileFormatView: View {
    let store: StoreOf<SettingReducer>

    var body: some View {
        SelectionListView(
            title: String(localized: "ファイル形式"),
            items: Array(Constants.FileFormat.allCases),
            itemLabel: { $0.rawValue },
            isSelected: { $0.rawValue == store.selectedFileFormat },
            onSelect: { store.send(.selectFileFormat($0.rawValue)) }
        )
    }
}

struct SamplingFrequencyView: View {
    let store: StoreOf<SettingReducer>

    var body: some View {
        SelectionListView(
            title: String(localized: "サンプリング周波数"),
            items: Array(Constants.SamplingFrequency.allCases),
            itemLabel: { $0.stringValue },
            isSelected: { $0.rawValue == store.samplingFrequency },
            onSelect: { store.send(.samplingFrequency($0.rawValue)) }
        )
    }
}

struct QuantizationBitDepthView: View {
    let store: StoreOf<SettingReducer>

    var body: some View {
        SelectionListView(
            title: String(localized: "量子化ビット数", table: "Settings"),
            items: Array(Constants.QuantizationBitDepth.allCases),
            itemLabel: { $0.stringValue },
            isSelected: { $0.rawValue == store.quantizationBitDepth },
            onSelect: { store.send(.quantizationBitDepth($0.rawValue)) }
        )
    }
}

struct NumberOfChannelsView: View {
    let store: StoreOf<SettingReducer>

    var body: some View {
        SelectionListView(
            title: String(localized: "チャネル", table: "Settings"),
            items: Array(Constants.NumberOfChannels.allCases),
            itemLabel: { "\($0.rawValue)" },
            isSelected: { $0.rawValue == store.numberOfChannels },
            onSelect: { store.send(.numberOfChannels($0.rawValue)) }
        )
    }
}

struct MicrophonesVolumeView: View {
    let store: StoreOf<SettingReducer>

    var body: some View {
        SelectionListView(
            title: String(localized: "マイクの音量", table: "Settings"),
            items: Array(Constants.MicrophonesVolume.allCases),
            itemLabel: { "\(Int($0.rawValue))" },
            isSelected: { $0.rawValue == store.microphonesVolume },
            onSelect: { store.send(.microphonesVolume($0.rawValue)) }
        )
    }
}

// MARK: - Diagnostics Share

/// 診断情報を本文のまま見せて、共有（メール添付・コピー）できるようにするシート。
/// 何を送ることになるのかユーザーが読んでから送れる形にしている。
struct DiagnosticsShareView: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle(String(localized: "診断情報", table: "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Text(String(
                    localized: "この内容に録音の音声や文字起こしは含まれません。件数・サイズ・端末情報だけです。",
                    table: "Settings"
                ))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "閉じる", table: "Settings"), action: onClose)
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: text)
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    SettingView(
        store: Store(
            initialState: SettingReducer.State(
                selectedFileFormat: "WAV",
                samplingFrequency: 44100.0,
                quantizationBitDepth: 16,
                numberOfChannels: 2,
                microphonesVolume: 75.0,
                developerSupported: false,
                hasPurchasedPremium: false
            )
        ) {
            SettingReducer()
        },
        admobUnitId: ""
    )
    .preferredColorScheme(.light)
}
