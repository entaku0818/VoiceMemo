# シンプル録音 App Store Appプレビュー制作報告

2026-12-03 / 専用スペースのVoiceMemoリード。日本語・iPhone向け1本。実操作録画を編集した完成MP4を制作。ASCアップロード・提出・公開は実施していない。

## 成果物

- 完成MP4: `/Users/entaku/repository/VoiceMemo/docs/app-preview/assets/voilog-app-preview-ja-iphone.mp4`
- ポスターフレーム（5秒）: `/Users/entaku/repository/VoiceMemo/docs/app-preview/assets/poster-5s.png`
- ローカル再生ページ: `/Users/entaku/repository/VoiceMemo/docs/app-preview/review.html`
- 台本・カット位置: `docs/app-preview/edit.json`
- 再制作手順: `docs/app-preview/README.md`
- 撮影・編集・フレーム抽出・検証: `capture.py`, `render.py`, `frames.py`, `validate.py`
- 生録画: `/private/tmp/voilog-app-preview-capture-final/raw.mov`
- 実操作UIテスト結果: `/private/tmp/voilog-app-preview-capture-final/capture.xcresult`
- 検証記録: `docs/app-preview/evidence/`（ffprobe、機械検証、4fpsの80フレーム、代表フル解像度PNG、実操作ログ、出典とハッシュ）

完成動画は約28.5MBでGitへ保存。生録画とビルド・xcresultはローカル制作素材として保持しGit対象外。従来のPNGアセットと同様に成果物をrepo内へ置き、既存LFS設定は存在しない。`scripts/__pycache__/` の既存未追跡差分は保全。

## 台本

| 動画内の時刻 | 実画面・操作 | 字幕 |
|---|---|---|
| 0–2.5秒 | 録音準備画面 | 残したい声を、すぐ録音 |
| 2.5–8.5秒 | 録音開始・録音時間とタイムラインが進行 | ワンタップで録音スタート |
| 8.5–12秒 | 停止後のタイトル入力・保存ボタン操作 | 名前を付けて、分かりやすく |
| 12–15秒 | 保存した録音が一覧へ表示 | 保存した録音は一覧へ |
| 15–20秒 | 一覧から再生、再生位置が進行 | 一覧から、すぐ聴き返す |

全編に「広告非表示はプレミアム」を表示。価格表記なし。ダミータイトルは「声のメモ」。不要な待ちとタイトル入力の一部をカットし、各カットの速度は1倍。ホーム画面・他アプリ画面は完成版へ入れない。録音は静かなデモで、音声を訴求しない無音版。映像用の架空UIや録音・Repositoryのモックは使用していない。

## 公開版との対応

2026-12-03にAppleの公開lookup APIで、日本App Storeの公開版 **1.17.6** を確認。記録は `evidence/public-version.json`。

- 公開アプリ: `com.entaku.VoiLog` / App Store ID `6443528409`。
- 提出ソース: `6039324f75fe8ce097543c5f12dbfe0643756eca`（1.17.6 / build35）。
- 作業開始時main: `da840c7e`。`git diff 6039324f HEAD -- ios/VoiLog` は空で、アプリコードは提出ソースと一致。
- 撮影は同ソースのDebug Simulatorビルド（`com.entaku.VoiLogDevelop`）。実際の録音・Core Data保存・再生処理を使用。
- 専用端末: `VoiLog-AppPreview-20261203`、iPhone 17 Pro Max、iOS27.0、UDID `01E26842-E3FE-4883-93EF-E3C6CD5C1A30`。他担当の端末は停止していない。
- 起動引数で初回案内済み・プレミアムの既存UserDefaultsを設定し、広告を含まない状態を撮影。課金購入の実取引は行わず、広告非表示の条件は動画内に明記。
- 本番アプリのSwiftソースは変更していない。撮影テストは環境変数で明示的に有効化し、通常実行時はskipする。

## 検証

[Apple公式動画仕様](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/) と [制作ガイド](https://developer.apple.com/app-store/app-previews/) を2026-12-03に参照。対象はDynamic Island搭載iPhoneの縦動画。確認値は `evidence/apple-specs-2026-12-03.json`。

- 20.000秒、886×1920、30fps固定、600フレーム、MP4。
- H.264 High / Level4.0、progressive、yuv420p。動画ビットレートは10–12Mbps内。BT.709へ色変換、faststart付き。
- AAC LC、48kHz、2chステレオ、各トラック有効。エンコーダ指定256kbps。**無音のため実AACビットレートは約2.3kbps**となる。指定値と実測値を区別して記録し、ASCでの受入確認は未実施。
- 全編のffmpegデコードはエラーなし。`validate.py` のチェックは全項目成功。実値・SHA-256は `evidence/ffprobe.json`、`evidence/validation.json`。
- `build-for-testing` 成功。最終実操作UIテスト **1件成功、失敗0件**。録音状態・保存されたタイトル・再生中ボタンを検証。
- 初回の実操作テストは再生中アイコンをImage要素として検索して失敗。Button要素へ修正し、専用端末のダミーデータをリセットして最終収録をやり直した。
- Simulatorの可変fps素材では出力側trimによって意図しない時刻が選ばれたため、入力側シークとfpsの開始時刻指定へ修正。カットごとのフレーム内容を再確認。
- Chrome拡張の接続ホストは利用不可だったため、Chromeのネイティブ操作でローカル再生ページを開いた。全編再生完了表示を確認。保存時のキーボードが字幕と重なった箇所を上部の空白へ調整し、最終版も20.00 / 20.00秒の全編再生完了を確認。4fpsの全80フレームを目視し、保存ダイアログ・キーボード・一覧・再生操作を字幕が隠さないこと、他アプリやホーム画面の混入がないことを確認。

## 共有メモリの手動確認

`/Users/entaku/repository/memo/retrospective/memory.json` を直接読み、録音中心の訴求、main作業・通常push、ストア画像の代表プレビュー確認、専用端末による競合回避を適用。フックの実行を共有メモリ確認の代わりにはしていない。

## 未確認事項・範囲外

- ASCのアップロード受入・処理・審査は今回未実施。特に無音AACの実ビットレートについてASC側の検査は未確認。
- 実機での録音品質・再生音質は検証対象外。完成版は意図した無音。AI・文字起こし・購入操作は紹介していない。
- iPad、横動画、他言語は制作対象外。
- UIテストログにProgressViewの範囲補正警告があるが、最終動画内の主要操作の成立と再生位置の進行を確認。今回アプリの修正は行っていない。

## Git反映

mainの最新化は着手時に完了（Already up to date）。成果物コミット `8f9a51c83e0db24f9f2b63fd9d8c56feca3b47ae` を `origin/main` へ通常pushし、`git ls-remote origin refs/heads/main` のSHA一致を確認。PR・リリースタグは作成していない。

当該成果物コミットの [iOS CI](https://github.com/entaku0818/VoiceMemo/actions/runs/47040847958) は確認時点で `queued`。ローカルの撮影ビルド・操作テスト・完成動画検証は成功。CIの完了結果は未確認として区別する。Git反映結果のこの追記は別のドキュメントコミットとして保存する。

完成MP4 SHA-256: `ccc1c681d8fdd09c549277076777eff039b9f2efcaa50b621c32d134d45a2a33`。ファイルサイズ: 28493416 bytes。
