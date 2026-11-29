//
//  AppIconSettingView.swift
//  VoiLog
//
//  Created by 遠藤拓弥 on 2026.05.25.
//

import SwiftUI
import ComposableArchitecture

// MARK: - AppIconSettingView

struct AppIconSettingView: View {
    @SwiftUI.Bindable var store: StoreOf<AppIconFeature>

    /// 課金処理は Singleton を直接参照せず TCA Dependency 経由で注入する。
    /// テスト・Preview では `previewValue` / `testValue`（MockPurchaseManager）が解決される。
    @Dependency(\.purchaseManager) var purchaseManager

    private let columns = [
        GridItem(.flexible()),
        GridItem(.flexible()),
        GridItem(.flexible())
    ]

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(AppIconFeature.AppIcon.allCases) { icon in
                        iconCell(icon)
                    }
                }
                .padding(.vertical, 12)
            }

            AppIconExportView(store: store.scope(state: \.exportFeature, action: \.exportFeature))

            if !store.hasPurchasedPremium {
                Section {
                    NavigationLink(destination: PaywallView(purchaseManager: purchaseManager, source: PaywallSource.appIcon.rawValue)) {
                        HStack(spacing: 12) {
                            Image(systemName: "crown.fill")
                                .foregroundStyle(.yellow)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(localized: "プレミアムにアップグレード"))
                                    .fontWeight(.semibold)
                                    .foregroundColor(.primary)
                                Text(String(localized: "全カラーバリエーションを解放"))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if let errorMessage = store.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
        }
        .navigationTitle(String(localized: "アイコンカスタマイズ"))
        .listStyle(.grouped)
        .onAppear { store.send(.onAppear) }
        .sheet(item: Binding(get: { store.exportFeature.shareItem }, set: { item in
            if item == nil { store.send(.exportFeature(.shareDismissed)) }
        })) { item in
            ShareSheet(items: [item.url])
        }
        .overlay {
            if store.isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    @ViewBuilder
    private func iconCell(_ icon: AppIconFeature.AppIcon) -> some View {
        let isSelected = store.selectedIcon == icon
        let isLocked = icon.isPremium && !store.hasPurchasedPremium

        Button {
            store.send(.selectIcon(icon))
        } label: {
            iconCellContent(icon: icon, isSelected: isSelected, isLocked: isLocked)
        }
        .accessibilityIdentifier(icon.rawValue)
        .accessibilityLabel(icon.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .buttonStyle(.plain)
        .disabled(store.isLoading || isLocked)
    }

    @ViewBuilder
    private func iconCellContent(icon: AppIconFeature.AppIcon, isSelected: Bool, isLocked: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack {
                // 実際のアイコン画像
                Image(icon.previewImageName)
                    .resizable().scaledToFill()
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)

                // 選択済みインジケーター
                if isSelected {
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.primary, lineWidth: 3)
                        .frame(width: 76, height: 76)

                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Color.primary, Color(uiColor: .systemBackground))
                                .font(.system(size: 20))
                                .padding(3)
                        }
                        Spacer()
                    }
                    .frame(width: 76, height: 76)
                }
            }

            Text(icon.displayName)
                .font(.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundColor(isLocked ? .secondary : .primary)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationView {
        AppIconSettingView(
            store: Store(
                initialState: AppIconFeature.State(hasPurchasedPremium: false)
            ) {
                AppIconFeature()
            } withDependencies: {
                $0.uiApplicationIconClient = .init(
                    setAlternateIconName: { _ in },
                    currentAlternateIconName: { nil }
                )
            }
        )
    }
}

#Preview("Premium User") {
    NavigationView {
        AppIconSettingView(
            store: Store(
                initialState: AppIconFeature.State(hasPurchasedPremium: true)
            ) {
                AppIconFeature()
            } withDependencies: {
                $0.uiApplicationIconClient = .init(
                    setAlternateIconName: { _ in },
                    currentAlternateIconName: { "AppIcon_Blue" }
                )
            }
        )
    }
}

#if DEBUG
/// Opens the real icon settings and OS icon client without purchases or network services.
enum AppIconUITestFixture {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--app-icon-ui-test") ||
        ProcessInfo.processInfo.arguments.contains("--app-icon-export-ui-test")
    }

    @MainActor
    @ViewBuilder
    static func makeView() -> some View {
        if ProcessInfo.processInfo.arguments.contains("--app-icon-export-ui-test") {
            withDependencies {
                $0.userDefaults.hasPurchasedProduct = { true }
                $0.purchaseManager = MockPurchaseManager()
            } operation: {
                NavigationStack {
                    SettingView(store: Store(initialState: SettingReducer.State(
                        selectedFileFormat: "WAV", samplingFrequency: 44100, quantizationBitDepth: 16,
                        numberOfChannels: 2, microphonesVolume: 75, developerSupported: false,
                        hasPurchasedPremium: true
                    )) { SettingReducer() }, admobUnitId: "")
                }
            }
        } else {
            directIconView
        }
    }

    @MainActor private static var directIconView: some View {
        NavigationStack {
            AppIconSettingView(store: Store(initialState: AppIconFeature.State(hasPurchasedPremium: true)) {
                AppIconFeature()
            } withDependencies: {
                $0.userDefaults.hasPurchasedProduct = { true }
                $0.purchaseManager = MockPurchaseManager()
            })
        }
    }
}
#endif
