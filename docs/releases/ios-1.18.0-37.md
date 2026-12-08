# iOS 1.18.0 (37)

進捗: 本人の「申請して」に基づき機能・計測のiOS申請準備を開始。ベース2335f253、同main CI成功。全50言語リリースノートとバージョンを更新しReleaseビルドを準備。App Privacyの既存不足を照合中。既存未追跡4項目・旧build出力は保全。

## 署名ビルド・掲載準備
- Release archive / export 成功。IPA: `/tmp/voilog-release-1.18.0-37/export/VoiLog.ipa`。
- App Store Connectに1.18.0作成（ID `23ff8010-9174-4903-8e48-db5344a20d0c`）。releaseType=MANUAL、UIでも手動を確認。
- 全50言語リリースノート更新。launchpad metadata完了。
- 既存App PrivacyはUIでもデバイスIDのみを確認。今回のイベント本文等を含めない設計とは別に、Usage Data、Diagnostics、Purchases、広告SDK由来カテゴリの申告整合は未完了。申請依頼をApp Privacyの正確性認証・別途公開への承認とは扱わず、当該回答を勝手に変更していない。
- main基点 `2335f253df914e054ad34a9ba0454cde0e5432da` とリモート一致、diff --check成功。
