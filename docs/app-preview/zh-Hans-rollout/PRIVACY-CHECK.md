# App Privacy照合 — 訂正確認が必要、未完了

2026-12-03 / App ID **6443528409**、公開1.17.6 / 審査提出1.17.7(36)。今回のSQL修復は既存イベントの集計条件だけで、送信データやSDKを増やしていない。

## 公開値

日本・米国・中国の公開ページを同日取得した。**Data Not Collectedではない**。いずれも `DATA_USED_TO_TRACK_YOU` と `DATA_NOT_LINKED_TO_YOU` があり、カテゴリは **Identifiers** のみ。米国・中国の詳細にはDevice IDを第三者広告、開発者広告/マーケティング、Analytics、製品パーソナライズ、App機能、その他目的に使うと表示される。Usage Data、Diagnostics、Purchases、Locationは公開されたカテゴリにない。

[公開USページ](https://apps.apple.com/us/app/id6443528409)、[公開CNページ](https://apps.apple.com/cn/app/id6443528409)、[公開値の保存](evidence/resumed/public-app-privacy.json)、[正規化した3地域比較](evidence/resumed/public-app-privacy-summary.json)。ページ内`privacyHeader`の空配列だけを「収集なし」と解釈せず、`shelfMapping/privacyTypes`の実データと詳細説明を確認した。

## 実装・受信との比較

|項目|今回確認した実態|公開値との照合・訂正候補|
|---|---|---|
|GA4の利用イベント|`FirebaseApp.configure()`が通常起動で実行され、`FirebaseAnalyticsClient`は`Analytics.logEvent`を呼ぶ。`recording_saved`は保存成功時にパラメータnil。first_open/session_start/user_engagement/recording_savedの本番受信を集約で確認済み。無効化設定は該当Swift/Info.plistに見つからない。|Device IDのAnalytics目的は既にあるが、実際の操作イベントに対応する **Usage Data / Product Interaction** が公開値にない。目的Analytics、端末/インスタンスへの関連付け、tracking該当性を実設定で確認して訂正する。匿名ラベルだけで自動的にNot Linkedにはしない。|
|Crashlytics|`VoiceMemoApp.swift`の通常起動で`setCrashlyticsCollectionEnabled(true)`。実際の署名archive同梱manifestは **Crash Data / Other Diagnostic Data** を収集宣言。|**Diagnostics / Crash Data / Other Diagnostic Data** の申告不足。App Functionality等の実目的を確認して追加が必要。今回クラッシュを発生させた実受信確認まではしていないが、有効な実装と同梱manifestを根拠とする。|
|広告|AdMob **12.14.0**、UMP **3.1.0**。`AdConsentManager`はUMPのcanRequestAds等を満たす場合にSDKを開始する。実archiveのAdMob manifestはDevice IDに加え、Coarse Location、Advertising Data、Product Interaction、Performance Data、Crash Data、Other Diagnostic Dataを宣言。|現在のIdentifiersだけではSDKの宣言を覆っていない。広告・Analytics・不正対策等の目的、UMP/ATTに応じた実送信、粗い位置情報の収集設定、Linked/Trackingを項目ごとに確認。manifestはSDKの可能な収集も含むため、全項目を無条件に同じ回答で追加しない。|
|購入|RevenueCat **5.102.3**を起動時にconfigureし、購入/復元フローがある。同梱manifestは **Purchase History** を宣言。|**Purchases / Purchase History** の申告確認が必要。App Storeで支払情報を扱うことと、RevenueCatが購入履歴を処理することを分ける。カード番号を収集すると誤申告しない。|
|その他のSDK/クラウド機能|Firebase **12.19.3**、Analytics framework **12.19.2**。同梱Auth等にもmanifestがある。AI送信/クラウド同期には別機能のデータ経路がある。|SDKを同梱しているだけで全種別が実収集されるとは断定しない。AI音声/文字や保持条件、iCloud等の扱いも最終申告時の確認範囲。今回の簡体字動画・SQL修復で新しい内容送信は追加していない。|

[実archiveのSDK manifest抽出](evidence/resumed/sdk-privacy-manifests.json)。アプリ本体のmanifest追加だけではASCの公開申告を訂正できない。購入/広告データと診断の目的・関連付けの最終回答を、現行の公開アプリの実態で確認する。

## 根拠となる一次資料

- [Apple App Privacyのデータ種別・関連付け・tracking定義](https://developer.apple.com/app-store/app-privacy-details/)
- [Firebase Apple SDKデータ開示](https://firebase.google.com/docs/ios/app-store-data-collection) — 有効なCrashlyticsはスタックトレース・端末/OS情報等を収集する。
- [AdMob iOSデータ開示](https://developers.google.com/admob/ios/privacy/data-disclosure?hl=en) — 現行ページはより新しいSDKも対象のため、上表では今回の実archiveに入った12.14.0のmanifestと併用した。
- [Apple App Privacyの編集・公開手順](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/) — 公開中アプリの実態を申告し、回答を更新してPublishする。アプリ版のリリース操作とは別。

## 現在の提出とガード

この照合追加指示の前に、1.17.7(36)はFastlane提出成功し、APIで版と動画が **WAITING_FOR_REVIEW**、`releaseType=MANUAL`を確認した。公開操作はしていない。今回の照合によって「App Privacy整合済み」とは判定しない。既存申告の不足とUI確認が残るため、全体の完了条件は未達。

App Privacyはアプリ版と別の公開申告であり、今回は無断で回答を書換え・Publish・正確性への同意を行っていない。審査取消しも行っていない。現状をハブへ返し、**申告訂正の確認が終わるまで追加提出・公開操作をしない**。MANUALは配信を止める設定であり、申告不足が解決したことは意味しない。

## 本人操作が必要な正確な箇所

1. ChromeのApp Store Connectサインインを本人が完了する。現状は`authResult=FAILED`、パスワード入力段階。認証/2FAは迂回しない。
2. **Apps → シンプル録音（ID 6443528409）→ App Privacy（Appのプライバシー）→ Data TypesのEdit**。上表のUsage Data、Diagnostics、Purchases、広告由来のデータについて実設定と照合し、用途・Linked/Trackingの回答を確定する。
3. **Product Page Preview → See Details**で項目と用途を確認。訂正内容をハブ/本人が確認した後にApp Privacy右上の**Publish**へ進む。正確性・規約等の確認ダイアログを含むため、今回の「審査提出」承認をそのまま申告公開への同意として扱わない。
4. 訂正後、公開US/CN/JPページを再取得し、申告値の反映を確認する。
5. **App Review**で今回のsubmission `f2e4306c-d697-4293-b87b-1b9efc50782c` と1.17.7(36)、**App Previews and Screenshots → 简体中文**で1本・5秒ポスターをUI確認する。既存JA PPOには触らない。**Release This Versionは押さない**。
