# iOS 1.18.0 (37)

結果: iOS 1.18.0（37）は審査提出済み。独立APIでWAITING_FOR_REVIEW、build37 VALID、releaseType=MANUALを確認。ストア公開はしていない。既存未追跡4項目・旧build出力は保全。

## 署名ビルド・掲載準備
- Release archive / export 成功。IPA: `/tmp/voilog-release-1.18.0-37/export/VoiLog.ipa`。
- App Store Connectに1.18.0作成（ID `23ff8010-9174-4903-8e48-db5344a20d0c`）。releaseType=MANUAL、UIでも手動を確認。
- 全50言語リリースノート更新。launchpad metadata完了。
- 既存App PrivacyはUIでもデバイスIDのみを確認。今回のイベント本文等を含めない設計とは別に、Usage Data、Diagnostics、Purchases、広告SDK由来カテゴリの申告整合は未完了。申請依頼をApp Privacyの正確性認証・別途公開への承認とは扱わず、当該回答を勝手に変更していない。
- main基点 `2335f253df914e054ad34a9ba0454cde0e5432da` とリモート一致、diff --check成功。

## アップロードと提出経過
- IPAアップロード成功。Delivery UUID: `6c43af27-4abb-488c-8beb-009b787a05ff`、32,431,956 bytes。
- 50/50ロケールのWhat's Newが正本と一致。100画像セット、750画像がCOMPLETE（[照合結果](ios-1.18.0-37/listing-check.json)）。既存画像を継承し、削除・再アップロードは省略。
- 提出ソースmain・v1.18.0: `ba7a6b810e0ea6911f17b92fa57bbda93366d5a4`。リモートの一致を検証済み。
- [当該main CI](https://github.com/entaku0818/VoiceMemo/actions/runs/48186990519)は成功。機能・計測コミットの既存CIも成功。
- 初回`launchpad ios submit --version 1.18.0`はApple 409「関連buildが存在しない」で未受理。アップロード完了後のbuild37処理を待ち、VALID確認後に関連付けて再提出する。
- [実archiveのSDK privacy manifest](ios-1.18.0-37/sdk-privacy-manifests.json)を保存。App Privacy申告整合は未解消で、申告公開操作はしていない。

## 最終確認
- Appleのbuild37処理完了（VALID）後、build ID `6c43af27-4abb-488c-8beb-009b787a05ff` を版に関連付け、`launchpad ios submit --version 1.18.0`成功。
- 独立API再取得: **WAITING_FOR_REVIEW / build37 / MANUAL**。[検証JSON](ios-1.18.0-37/submission.json)。
- ソースCI `ba7a6b81` は成功。後続は本申請の証跡のみのコミットで、ソース変更なし。
- 承認・公開は未確認。App Privacyの既存申告不足（上述）は未解消。申請済みであることと申告整合の完了を区別する。
