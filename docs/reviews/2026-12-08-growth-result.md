# シンプル録音 DL改善（2026-12-08）

状態: 日本語訴求・レビュー画像の準備と検証完了。ストア更新・公開・審査提出なし。リードが直接確認した。

## 経過と保全

- 依頼書のシンプル録音・共通条件を確認し、着手直後に本ファイルへ進捗を記録。
- 着手時 main / `2c40f592ef58cb16fa970795c93c6f5663dd865f`。origin/mainも同一SHAであることをネットワーク読み取り確認。
- 既存未追跡の `docs/app-preview/LANGUAGE-AUDIT.md`、`docs/app-preview/language-audit-2026-12-04/`、`docs/ios-idle-lock-2026-12-06.md`、`scripts/__pycache__/` を保全。保留リリース・idle-lock作業は再開していない。
- ios-screenshotスキルと既存 `fastlane/hero_screenshot/compose.py` を利用。アプリ本体・アップロード対象metadata/screenshotsは変更していない。

## 現行実装と掲載の照合

2026-12-08にApp Store ConnectのGETと日本の公開ストアlookupを実施。読み戻しは [ASC](2026-12-08-growth/asc-readback.json) と [公開版](2026-12-08-growth/public-jp.json)。公開画像8枚は同ディレクトリのpublic-01〜08.png（公開APIの縮小画像・掲載順）。

- 最新公開版は1.17.7 / READY_FOR_SALE。取得したバージョン一覧・appInfosには編集用次バージョンなし。過去の1.17.7提出準備・保留の記録と現在状態を区別した。外部ですでに公開された履歴を今回の成果とはしていない。
- 公開名「シンプル録音 - ボイスレコーダー・文字起こし」、副題「会議・講義の音声メモ、AI議事録と要約」。ASCの日本語名・副題・説明とローカル `fastlane/metadata/ja/` が一致。公開APIの説明も一致。
- 現行先頭は「ワンタップですぐ録音」、2枚目は倍速・リピート、3枚目は会議・講義・取材。今回の案は手軽さを維持し、録音後の使い道と発声・プレゼン練習を具体化する。

| 訴求 | 実装根拠 | 判断 |
|---|---|---|
| 手軽な録音 | Recording/RecordingFeature.swift、公開1枚目の録音画面 | 先頭で訴求 |
| 速度変更・ABリピート | Playback/PlaybackFeature.swift、公開2枚目の操作UI | 練習用途に結び付ける。自動採点などは広告しない |
| タイトル・保存テキスト検索 | Playback/PlaybackFeature.swift:1460付近、data/VoiceMemoRepository.swift | title / textのみ。aiTranscriptionText、議事録、音声全体の全文検索とは言わない |
| 録音共有 | Playback/PlaybackFeature.swift:1653付近 | 説明に採用 |
| 文字起こし・テキスト共有 | Transcription/TranscriptionFeature.swift:383付近、Playback/TranscriptionTabView.swift | 既存7枚目をレビュー3枚目に使用。文字起こし条件を併記 |
| 要約・TODO議事録 | Transcription/MeetingMinutesView.swift / MeetingMinutesFeature.swift | 説明ではプレミアム条件を明記 |
| 話者分離 | server/transcription/main.go:385、構造化speaker出力、Transcription/TranscriptionTabsView.swift:398 | 生成・表示コードあり。現在のサーバー配備状態・実音声での精度は今回未検証。新コピーには採用しない |
| 振り返り通知 | Notifications/NotificationScheduler.swift | D1/D3と毎日の録音促進通知。過去録音の振り返り通知は確認できず、広告しない |

AGENTSの旧/新アーキテクチャ説明と異なり、現行 `VoiceMemoApp.swift:164` の通常起動はVoiceAppView。実コードを優先した。今回はコード変更なし。

## レビュー素材

[3枚一覧](2026-12-08-growth/contact-sheet.jpg)

1. [先頭: さっと録って、あとで活かす](2026-12-08-growth/01-record.png) — 既存実録音画面と既存ヒーロー合成機構。
2. [発声・プレゼン練習を 録って、聴き返す](2026-12-08-growth/02-listen.png) — 既存2枚目の再生UI。汎用サンプル録音名は保持。
3. [会話や会議の内容を 文字でも振り返る](2026-12-08-growth/03-review.png) — 既存7枚目の文字起こしUI。利用条件を説明欄・アプリ内で確認する旨を追加。

アプリ画面は既存撮影・描画素材を再利用したレビュー用合成であり、新しい実機キャプチャではない。アプリUIを架空に追加していない。先頭3枚のみの構成案で、残りの順番は現行4→5→6→3→8を仮案とし、今回は画像未制作。iPad・他言語は今回対象外、全ロケール提出用検証は実施していない。

副題案（20文字）: **音声メモから会議、発声・プレゼン練習まで**。タイトルは現状維持で「AI」を含まない。

- [副題原稿](2026-12-08-growth/subtitle.txt) / [公開との差分](2026-12-08-growth/subtitle.diff)
- [説明全文案](2026-12-08-growth/description.txt) / [公開との差分](2026-12-08-growth/description.diff)

説明は冒頭と利用場面を更新し、検索対象を限定。文字起こしの広告視聴・プレミアム、議事録のプレミアム、クラウド送信への同意、結果の確認についての条件を維持。アップロード対象外へ保存した。

## 検証

- `python3 docs/reviews/2026-12-08-growth/render.py`: PASS。3枚のPNG再生成、1320×2868、RGB/アルファなし、PNGデコード、見出し幅を確認。[寸法・SHA256](2026-12-08-growth/validation.json)。
- 3枚一覧を目視: 見出しとチップの文字切れ・画面の重なりなし。3枚目の利用条件注記も確認。
- 日本語副題30文字以下・タイトルにAIなし・公開原稿とローカル一致をPythonで確認: PASS。
- `git diff --check`: PASS。アプリコード変更なしのためビルド・端末動作・サーバー音声処理は今回実行していない。素材検証を機能の動作保証とはしない。
- 今回のレビュー素材のみコミット対象。公開/審査/ストアへのアップロード操作なし。

## 公開後の観測（今回は開始しない）

依頼書の基準: 11/22–12/5のDL223、前14日180。impressions6888 / views322。国・流入混合のため公式CVRとは呼ばない。将来公開する場合、公開日・他変更・配信国・欠測を記録し、同曜日14日でDLと表示・閲覧を比較する。公開前の本作業だけではDL改善の効果は判定できない。

## Git反映

今回の成果物コミットは `docs/reviews/` の本記録と専用ディレクトリに限定。pushは自動承認レビューにより拒否されたため実施していない。理由は「protected/default origin/mainへの変更について、ローカルレビュー素材の作成と公開なしは許可されたが、remote main変更の明示許可がない」。依頼書にcommit/pushの指定があるが、拒否後の直接push再申請は行わず、明示許可待ち。リモート最新の確認値は着手時SHAのまま。ローカルコミットSHAは完了応答で報告し、`git log -1 -- docs/reviews/2026-12-08-growth/` でも回収可能。

成果物ローカルコミット: `b5fa773fb4b7e5035c41033ba69f1a60797223c5`。push未実施。コミット後のstatusで既存未追跡4項目のみ残ることを確認した。このSHA追記は後続の記録コミットに保存する。

### リモート反映完了（2026-12-08追記）

ハブから、ユーザー承認・AGENTSのmain通常commit/push方針を根拠に、今回成果物のみの通常pushを再試行する明示指示を受領。直前のorigin/mainが `2c40f592ef58cb16fa970795c93c6f5663dd865f` であり、差分が今回成果物と記録のみであることを再確認した。

`git push origin 4b9e2d89:refs/heads/main` 成功。`git ls-remote origin refs/heads/main` の結果は `4b9e2d89d55ce194f8cbcd12fbe88c249c57f7da` で一致。ブランチ保護による拒否なし、force push・PR・迂回なし。上記の「push未実施・明示許可待ち」は当初経過で、この追記により解消。公開・審査提出なし。

成果物SHAの [iOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/48069399755) は確認時 `in_progress`。素材検証は上記PASS、CIの成功はこの時点では未確定。
