# VoiLog SNS動画 引き渡し

2026-12-15。SNS担当向け完成動画。こちらから投稿は行っていない。

## 絶対パス

- MP4: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/voilog-social-ja.mp4`
- ポスター: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/poster.png`
- 再現スクリプト: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/render.py`
- X/Shorts投稿文: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/posts.md`
- 全区間48フレーム一覧: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/contact-sheet.jpg`
- 機械検証: 同ディレクトリ `ffprobe.json`, `validation.json`。

再現: `python3 docs/social-promo/2026-12-15/render.py`。ffmpeg/ffprobeとmacOSヒラギノフォントを使用。元実録素材はGit保存済みの `docs/app-preview/assets/voilog-app-preview-ja-iphone.mp4`。SHA256 `ccc1c681d8fdd09c549277076777eff039b9f2efcaa50b621c32d134d45a2a33`。元の生MOVは現環境に存在しない。巨大な中間素材は保存せず、完成MP4とポスターを既存アセット方針に従ってGit管理する。

## 台本と編集

| 秒 | 訴求・実画面 |
|---|---|
| 0–2.5 | 「思いついたこと、忘れる前に。」録音準備。冒頭2秒でアイデアメモ用途を提示 |
| 2.5–8.5 | 「声のメモで、残しておこう。」実録音開始・タイマー進行 |
| 8.5–12 | 「名前を付ければ、あとで探せる。」実際の保存ダイアログ・ダミー名「声のメモ」 |
| 12–15 | 同字幕、保存済みの一覧 |
| 15–20 | 「保存した声を、すぐ聴き返す。」実再生と再生位置の進行 |
| 20–24 | 「そのアイデアを、声で残そう。」正式アプリ名・App Store検索CTA |

元Appプレビューを無加工転載せず、1080幅の背景と用途別の冒頭/段階字幕、アプリ名常時表示、独立4秒CTAを追加した宣伝版。実画面自体は加工・架空UI置換なし。実録字幕も残して操作内容を明示。無音AACでBGM/TTSなし、音質・録音内容を訴求しない。広告非表示はプレミアム設定と明記。顧客データ・実会議・個人情報は含まない。

## 公開機能照合

Apple公式lookupを2026-12-15取得 (`store-lookup.json`)。日本公開版1.18.0、正式名「シンプル録音 - ボイスレコーダー・文字起こし」。公式URL https://apps.apple.com/jp/app/id6443528409 。紹介文で1タップ録音・保存音声の聴き返し・名前変更を確認。

実録は1.17.6ソース6039324fのDebug Simulator。公開1.18.0の提出ソースba7a6b8まで `ios/VoiLog/Voice` の差分は空 (`public-ui-diff.txt`)。今回映す旧録音・保存・再生の実装に変更なし。1.18.0で追加された利用場面タグ・検索・通知などは映しておらず、現在の未公開main機能も使用していない。そのため撮り直しは不要と判断した。1.18.0実機そのものを再収録してはいない。撮影の実操作テスト・課金設定は `docs/app-preview/REPORT.md` に記録済み。購入取引や無料で広告非表示になることは主張しない。

## 検証と残る制約

24.000秒・1080x1920・30fps・720フレーム、H264 High/yuv420p、AAC 48kHz stereo、faststart。全24秒のffmpegデコードはエラーなし。全区間を0.5秒間隔48フレームで目視、さらに動画検査ツールで0–24秒を2秒間隔12フレーム確認。録音タイマー、保存名、一覧、再生位置、20秒からのCTA、字幕の重なりと機密混入を確認。画面上のタップ対象・保存ダイアログを新字幕で隠していない。

Chrome接続ホストとQuickTimeは利用不可。sandbox内ffplayは表示初期化に失敗 (`playback.log`)。その後、承認されたローカルffplayで24秒全編を再生し、autoexitの正常終了（exit 0）を確認した (`playback-success.log`、警告なし)。プレイヤーの画面を連続目視する接続は利用できず、視覚内容は上記全区間フレームで検証。無音は意図した仕様。SNS担当でも公開前の通し目視を推奨。実機音質・SNS側再圧縮・投稿成功は未確認。

## Gitと引き渡し条件

既存未追跡ファイルとローカルmainの未pushコミットffc3fb9aを保全。origin/main=d0fcfd6bを取得確認。今回フォルダだけをそのリモートmainに積む隔離checkoutを使用し、今回分だけmainに通常pushする。ローカルmainの既存コミットは送らない。PR・投稿・アプリソース変更なし。

反映結果: 成果物コミット `ec1c393a1baefbbd06e3005223627bf7440feafb` をorigin/mainへpush成功。`git ls-remote origin refs/heads/main` で一致確認。既存ローカルmainは未変更。CI結果は未確認（アプリコード変更なし、動画検証は上記の通り）。この反映記録のみ後続docsコミットで保存する。

## 品質改善版（旧版は保全）

2026-12-15の追加依頼によりquality-v2を制作。旧版15秒の見出し重複を修正し、録音/保存/再生の実画面を字幕なしの範囲で拡大。21秒版の成果物・公開版照合・全境界検証は `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/REPORT.md` を参照。投稿キューの差替えは行っていない。
