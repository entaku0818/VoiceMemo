# VoiLog quality-v2 引き渡し

2026-12-15。旧版はそのまま保全。今回版は独立ファイルで、投稿・投稿キュー差替え・新規認証を行っていない。素材/完成出力/検証PNGはストレージ掃除の保持対象。

## 成果物の絶対パス

基準フォルダ: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/`

- 完成MP4: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/voilog-social-ja-quality-v2.mp4`
- ポスター: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/poster.png`
- 投稿文: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/posts.md`
- 再現編集: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/render.py`
- 再現検証: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/validate.py`
- スマホ幅360pxの全区間レビュー: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/quality-v2/evidence/phone-contact.jpg`
- 全カット境界の前後2フレーム: 同evidenceの `boundary-090.jpg`, `boundary-210.jpg`, `boundary-255.jpg`, `boundary-330.jpg`, `boundary-480.jpg`。旧不具合15秒の前後2フレームは `boundary-450.jpg`。フル解像度は `frame-NNN.png`。
- 旧版: `/Users/entaku/repository/VoiceMemo/docs/social-promo/2026-12-15/voilog-social-ja.mp4`

再現: `python3 docs/social-promo/2026-12-15/quality-v2/render.py` → `python3 docs/social-promo/2026-12-15/quality-v2/validate.py`。macOSのヒラギノフォントとffmpeg/ffprobeを使用。台本/素材の開始時刻/拡大矩形は `edit.json`。元実録MP4は `docs/app-preview/assets/voilog-app-preview-ja-iphone.mp4`、SHAはvalidation.json参照。

## 変更前後

旧版は24秒。既存実録字幕・上見出し・下ブランドが同時表示され、15.000秒で `between(t,8.5,15)` と `gte(t,15)` が同時に真となり、見出しが重複した。前回の疎なフレーム確認で見逃した実不具合。

v2は21秒。元字幕が入らない範囲を実画面から切り抜いて拡大し、見出しは各カット1つだけ。旧素材内字幕を塗りつぶしたり、UIを捏造したりしていない。通常カットのブランド常時表示をやめ、最後のCTAに集約。下部は拡大デモ/広告非表示条件のみ。936px幅の実画面パネルで、旧版700px幅より操作対象を大きく表示する。

録音準備の待ちと保存前のダイアログ移動を詰めた。録音ボタンの変化→タイマー進行→保存名と保存ボタン→保存済一覧→再生位置進行が読める。編集途中レビューで保存ダイアログの移動中の切れを見つけ、安定表示後からの区間に再修正した。BGM/TTS/効果音なし、無音AACを維持。有料素材なし。

| v2秒（半開区間） | 内容 |
|---|---|
| [0,3) | 忘れる前に、声でメモ。録音ボタンを拡大、開始で停止/一時停止へ変化 |
| [3,7) | 思いついたことを、話す。録音タイマー/波形を拡大 |
| [7,8.5) | 名前を付けて保存。ダミー「声のメモ」と保存ボタン |
| [8.5,11) | 録音は、一覧に。保存された録音 |
| [11,16) | あとから、聴き返す。再生コントロールと進行 |
| [16,21) | アプリ名とApp Store検索CTA |

見出しの時間enable式を廃し、各カットに1見出しを焼き込み、整数フレームで連結。フレーム区間は [0,90), [90,210), [210,255), [255,330), [330,480), [480,630)。全630フレームが正確に1カットへ属することを検証。終端共有による字幕重複を構造的に除去。

## 公開版の表現

今回Apple公式lookupを再取得し `evidence/store-lookup.json` に保存。日本公開1.18.0、正式名「シンプル録音 - ボイスレコーダー・文字起こし」、公式URL https://apps.apple.com/jp/app/id6443528409 。録音・保存・名前付け・再生は公開紹介文と対応。

実録は1.17.6ソース6039324fのDebug Simulator。公開1.18.0提出ソースba7a6b8との `ios/VoiLog/Voice` 差分は空（親フォルダのpublic-ui-diff.txt）。今回も同じ録音/保存/再生画面だけを使用し、未公開機能は紹介しない。1.18.0実機の再収録ではないため「公開実機で検証済み」とは記載しない。課金取引は撮影せず、広告非表示がプレミアムであることを画面/投稿文に明示。ダミー1件のみ、顧客データなし。音質や無料機能の誇張なし。

## 検証

- ffprobe: 21.000秒、1080x1920、30fps、630フレーム、H264 High/yuv420p、AAC 48kHz stereo、faststart。
- 全編630フレームデコード: exit 0、エラーなし (`evidence/decode.log`)。
- 全編blackdetect: 98%以上の黒画面なし。背景の濃紺余白を黒抜けと混同しない (`evidence/black-audio.log`)。同ログの音声RMS/Peakは無音を検証。
- 全カット境界 ±2フレーム（5フレーム、旧15秒と両端も含む）をPNG抽出。見出し重複・黒抜け・前後フレームの不自然な混入を目視。全体は360px幅・1秒間隔で確認し、録音ボタン・保存ボタン・再生ボタン/進行とCTAが判読可能。
- 最終MP4をffplayで21秒通し再生し、autoexit正常終了(exit 0)、警告なし (`evidence/playback.log`)。
- 実機スクリーンでの連続目視、SNS再圧縮、第三者ユーザビリティテストは未確認。UI接続ホストの制約が継続しているため、全編目視再生成功とは表現しない。

## GitとSNS通知

既存未追跡差分・ローカルmainの未push履歴ffc3fb9aを保全。既存隔離checkout `/tmp/voilog-promo-delivery` のorigin/main最新640ee765から、quality-v2フォルダと親REPORTの案内だけを通常commit/pushする。旧MP4・旧投稿文・旧編集スクリプトは変更しない。SNS w58/social-promo-leadへ絶対パス・公開版照合・検証結果・新SHAを通知する。投稿先/認証は接続待ち、今回通知をキュー差替えの承認とはしない。

成果物コミット `2178058a97d234c82fca797dd1d7a1425f9ed816` をorigin/mainへpush成功。ls-remoteで同SHAを確認。映像SHA256はevidence/validation.json。反映結果のこの追記は後続docsコミットで保存。CIは未確認（アプリコード変更なし）。
