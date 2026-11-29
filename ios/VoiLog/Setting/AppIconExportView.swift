import SwiftUI
import ComposableArchitecture

struct AppIconExportView: View {
    @Bindable var store: StoreOf<AppIconExportFeature>
    @FocusState private var codeFocused: Bool

    var body: some View {
        Section {
            Text(String(localized: "ショートカットでホーム画面に追加する画像を作成します。アプリ本体のアイコンは変更されません。"))
                .font(.footnote)
                .foregroundStyle(.secondary)
            TextField(String(localized: "カラーコード"), text: Binding(
                get: { store.code }, set: { store.send(.codeChanged($0)) }
            ))
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .submitLabel(.done)
            .focused($codeFocused)
            .onSubmit { codeFocused = false }
            .onChange(of: codeFocused) { _, focused in
                if !focused { store.send(.normalizeCode) }
            }
            .accessibilityIdentifier("customIconHex")
            .disabled(!store.hasPurchasedPremium || store.isExporting)

            if let color = store.color {
                Text(color.hex)
                    .font(.caption.monospaced())
                    .accessibilityIdentifier("customIconNormalizedHex")
            } else {
                Text(store.isIncomplete
                     ? String(localized: "RGBを3桁または6桁で入力してください（例：#123ABC）。")
                     : String(localized: "無効なカラーコードです。0〜9、A〜Fの3桁または6桁を入力してください。"))
                    .font(.caption)
                    .foregroundStyle(store.isIncomplete ? Color.secondary : Color.red)
                    .accessibilityIdentifier("customIconValidation")
            }
            if let png = store.png, let image = UIImage(data: png) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 160)
                    .overlay(Rectangle().stroke(.secondary.opacity(0.3)))
                    .accessibilityLabel(String(localized: "アイコン画像プレビュー") + " " + (store.previewHex ?? ""))
                    .accessibilityIdentifier("customIconPreview")
            } else if store.color != nil && store.errorMessage == nil {
                ProgressView()
                    .accessibilityLabel(String(localized: "アイコン画像プレビュー"))
            }
            if let message = store.errorMessage {
                Text(message).foregroundStyle(.red)
                Button(String(localized: "再試行")) { store.send(.codeChanged(store.code)) }
                    .disabled(!store.hasPurchasedPremium)
            }
            Button {
                codeFocused = false
                store.send(.shareTapped)
            } label: {
                Label(String(localized: "PNG画像を共有"), systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("shareCustomIconPNG")
            .disabled(!store.canExport)
            if !store.hasPurchasedPremium {
                Text(String(localized: "全カラーバリエーションを解放"))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(String(localized: "カスタムカラー画像"))
        } footer: {
            Text(String(localized: "1024×1024 PNG・不透明な単色背景。保存した画像はショートカットの「ホーム画面に追加」で選べます。"))
        }

    }
}
